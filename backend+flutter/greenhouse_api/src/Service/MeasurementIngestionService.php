<?php

namespace App\Service;

use App\Dto\MeasurementBatchDto;
use App\Entity\Device;
use App\Entity\Measurement;
use App\Entity\Sensor;
use App\Exception\ApiException;
use Doctrine\DBAL\Exception\UniqueConstraintViolationException;
use Doctrine\ORM\EntityManagerInterface;

final class MeasurementIngestionService
{
    public function __construct(
        private readonly EntityManagerInterface $entityManager,
    ) {
    }

    public function ingest(Device $device, MeasurementBatchDto $batch): array
    {
        /** @var array<string, Sensor> $sensorsByType */
        $sensorsByType = [];
        foreach ($device->getSensors() as $sensor) {
            $sensorsByType[$sensor->getType()] = $sensor;
        }

        $now = new \DateTimeImmutable();
        $savedIds = [];

        try {
            $this->persistBatch($device, $batch, $sensorsByType, $now, $savedIds);
        } catch (UniqueConstraintViolationException) {
            // Même capteur + même horodatage déjà enregistré : renvoi d'un lot après coupure réseau (T4).
            throw new ApiException(409, 'DUPLICATE_MEASUREMENT', 'Ces mesures ont déjà été enregistrées.');
        }

        return [
            'status' => 'ok',
            'deviceId' => $device->getId(),
            'saved' => count($savedIds),
            'lastSeenAt' => $device->getLastSeenAt()?->format(\DateTimeInterface::ATOM),
        ];
    }

    /**
     * @param array<string, Sensor> $sensorsByType
     * @param Measurement[]         $savedIds
     */
    private function persistBatch(Device $device, MeasurementBatchDto $batch, array $sensorsByType, \DateTimeImmutable $now, array &$savedIds): void
    {
        $this->entityManager->wrapInTransaction(function () use ($device, $batch, $sensorsByType, $now, &$savedIds): void {
            foreach ($batch->readings as $index => $reading) {
                $sensor = $sensorsByType[$reading->sensor] ?? null;
                if ($sensor === null) {
                    throw new ApiException(
                        422,
                        'UNKNOWN_SENSOR',
                        sprintf('Capteur "%s" non configure pour cet appareil.', $reading->sensor)
                    );
                }

                $measuredAt = $this->parseMeasuredAt($reading->measuredAt, $now, $index);

                $measurement = (new Measurement())
                    ->setSensor($sensor)
                    ->setValue((float) $reading->value)
                    ->setMeasuredAt($measuredAt)
                    ->setCreatedAt($now);

                $this->entityManager->persist($measurement);
                $savedIds[] = $measurement;
            }

            $device->touch();
            $this->entityManager->flush();
        });
    }

    private function parseMeasuredAt(?string $raw, \DateTimeImmutable $fallback, int $offsetUs): \DateTimeImmutable
    {
        if ($raw === null || trim($raw) === '') {
            return $fallback->modify(sprintf('+%d microseconds', $offsetUs));
        }

        try {
            return new \DateTimeImmutable($raw);
        } catch (\Throwable) {
            throw new ApiException(422, 'INVALID_TIMESTAMP', sprintf('Horodatage measuredAt invalide : "%s".', $raw));
        }
    }
}
