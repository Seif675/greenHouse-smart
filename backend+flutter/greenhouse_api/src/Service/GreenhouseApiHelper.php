<?php

namespace App\Service;

use App\Entity\Command;
use App\Entity\Device;
use App\Entity\Measurement;
use App\Entity\Sensor;
use App\Entity\User;
use App\Exception\ApiException;
use App\Repository\DeviceRepository;
use App\Security\Voter\DeviceVoter;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\Security\Core\Authorization\AuthorizationCheckerInterface;
use Symfony\Component\Serializer\Normalizer\NormalizerInterface;

/**
 * Centralise la résolution d'appareils, les contrôles d'appartenance
 * et la sérialisation JSON uniforme des entités IoT.
 */
final class GreenhouseApiHelper
{
    /**
     * Capteurs standards créés automatiquement avec une nouvelle serre ESP32.
     */
    public const DEFAULT_SENSORS = [
        ['type' => 'temperature', 'unit' => '°C', 'label' => 'Température de l’air'],
        ['type' => 'air_humidity', 'unit' => '%', 'label' => 'Humidité de l’air'],
        ['type' => 'light', 'unit' => 'lux', 'label' => 'Luminosité'],
        ['type' => 'soil_moisture', 'unit' => '%', 'label' => 'Humidité du sol'],
    ];

    public function __construct(
        private readonly DeviceRepository $deviceRepository,
        private readonly ?AuthorizationCheckerInterface $authorizationChecker = null,
        private readonly ?NormalizerInterface $normalizer = null,
    ) {
    }

    public function requireAuthenticatedUser(?object $user): User
    {
        if (!$user instanceof User) {
            throw new ApiException(
                Response::HTTP_UNAUTHORIZED,
                'UNAUTHORIZED',
                'Authentification JWT requise.'
            );
        }

        return $user;
    }

    public function findDeviceOrFail(int $deviceId): Device
    {
        $device = $this->deviceRepository->find($deviceId);
        if (!$device instanceof Device) {
            throw new ApiException(
                Response::HTTP_NOT_FOUND,
                'DEVICE_NOT_FOUND',
                sprintf('Appareil #%d introuvable.', $deviceId)
            );
        }

        return $device;
    }

    public function requireOwnedDevice(int $deviceId, ?object $user, string $attribute = DeviceVoter::VIEW): Device
    {
        $authenticatedUser = $this->requireAuthenticatedUser($user);
        $device = $this->findDeviceOrFail($deviceId);

        // La décision est déléguée au DeviceVoter (autorisation Symfony) ;
        // le contrôle direct ne sert que hors conteneur (tests unitaires).
        $granted = $this->authorizationChecker !== null
            ? $this->authorizationChecker->isGranted($attribute, $device)
            : $device->getUser()?->getId() === $authenticatedUser->getId();

        if (!$granted) {
            throw new ApiException(
                Response::HTTP_FORBIDDEN,
                'FORBIDDEN',
                'Vous n’avez pas accès à cet appareil.'
            );
        }

        return $device;
    }

    public function provisionDefaultSensors(Device $device): void
    {
        $existingTypes = [];
        foreach ($device->getSensors() as $sensor) {
            $existingTypes[$sensor->getType()] = true;
        }

        foreach (self::DEFAULT_SENSORS as $spec) {
            if (isset($existingTypes[$spec['type']])) {
                continue;
            }

            $sensor = (new Sensor())
                ->setType($spec['type'])
                ->setUnit($spec['unit'])
                ->setLabel($spec['label']);

            $device->addSensor($sensor);
        }
    }

    public function serializeDevice(Device $device, bool $includeSensors = true): array
    {
        $data = [
            'id' => $device->getId(),
            'name' => $device->getName(),
            'location' => $device->getLocation(),
            'isActive' => $device->isActive(),
            'isOnline' => $this->isDeviceOnline($device),
            'lastSeenAt' => $device->getLastSeenAt()?->format(\DateTimeInterface::ATOM),
            'createdAt' => $device->getCreatedAt()->format(\DateTimeInterface::ATOM),
        ];

        if ($includeSensors) {
            $sensors = [];
            foreach ($device->getSensors() as $sensor) {
                $sensors[] = $this->normalizer !== null
                    ? $this->normalizer->normalize($sensor, 'json', ['groups' => ['sensor:read']])
                    : ['id' => $sensor->getId(), 'type' => $sensor->getType(), 'unit' => $sensor->getUnit(), 'label' => $sensor->getLabel()];
            }
            $data['sensors'] = $sensors;
        }

        return $data;
    }

    public function serializeMeasurement(Measurement $measurement, bool $includeDevice = false): array
    {
        $sensor = $measurement->getSensor();
        $device = $sensor?->getDevice();

        $payload = [
            'id' => $measurement->getId() !== null ? (int) $measurement->getId() : null,
            'sensor' => $sensor?->getType(),
            'unit' => $sensor?->getUnit(),
            'label' => $sensor?->getLabel(),
            'value' => $measurement->getValue(),
            'measuredAt' => $measurement->getMeasuredAt()->format(\DateTimeInterface::ATOM),
            'createdAt' => $measurement->getCreatedAt()->format(\DateTimeInterface::ATOM),
        ];

        if ($includeDevice && $device instanceof Device) {
            $payload['deviceId'] = $device->getId();
            $payload['deviceName'] = $device->getName();
        }

        return $payload;
    }

    public function serializeCommand(Command $command): array
    {
        // Sérialisation par le Serializer Symfony, limitée aux champs du groupe « command:read ».
        if ($this->normalizer !== null) {
            return $this->normalizer->normalize($command, 'json', [
                'groups' => ['command:read'],
                'datetime_format' => \DateTimeInterface::ATOM,
            ]);
        }

        return [
            'id' => $command->getId(),
            'deviceId' => $command->getDevice()?->getId(),
            'actuator' => $command->getActuator(),
            'action' => $command->getAction(),
            'durationSeconds' => $command->getDurationSeconds(),
            'value' => $command->getValue(),
            'status' => $command->getStatus(),
            'createdAt' => $command->getCreatedAt()->format(\DateTimeInterface::ATOM),
            'executedAt' => $command->getExecutedAt()?->format(\DateTimeInterface::ATOM),
        ];
    }

    /**
     * Considère un ESP32 en ligne s'il a communiqué au cours des 3 dernières minutes.
     */
    private function isDeviceOnline(Device $device): bool
    {
        if (!$device->isActive() || $device->getLastSeenAt() === null) {
            return false;
        }

        $now = new \DateTimeImmutable('now', new \DateTimeZone('UTC'));

        return ($now->getTimestamp() - $device->getLastSeenAt()->getTimestamp()) <= 180;
    }
}
