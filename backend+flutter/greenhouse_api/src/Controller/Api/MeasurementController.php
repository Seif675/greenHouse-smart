<?php

namespace App\Controller\Api;

use App\Dto\MeasurementBatchDto;
use App\Dto\ReadingDto;
use App\Entity\Measurement;
use App\Exception\ApiException;
use App\Repository\MeasurementRepository;
use App\Service\DeviceTokenAuthenticator;
use App\Service\GreenhouseApiHelper;
use App\Service\MeasurementIngestionService;
use Symfony\Bundle\FrameworkBundle\Controller\AbstractController;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\HttpKernel\Attribute\MapRequestPayload;
use Symfony\Component\Routing\Attribute\Route;

final class MeasurementController extends AbstractController
{
    #[Route('/api/measurements', name: 'api_measurements_ingest', methods: ['POST'])]
    public function ingest(
        Request $request,
        #[MapRequestPayload] MeasurementBatchDto $batch,
        DeviceTokenAuthenticator $authenticator,
        MeasurementIngestionService $ingestionService,
    ): JsonResponse {
        $device = $authenticator->authenticate($request, $batch->deviceId);
        $result = $ingestionService->ingest($device, $batch);

        return $this->json($result, 201);
    }

    #[Route('/api/devices/{id<\d+>}/measurements', name: 'api_device_measurements_list', methods: ['GET'])]
    public function listByDevice(
        int $id,
        Request $request,
        MeasurementRepository $measurementRepository,
        GreenhouseApiHelper $helper,
    ): JsonResponse {
        $device = $helper->requireOwnedDevice($id, $this->getUser());

        $sensorType = $request->query->get('sensor') ?? $request->query->get('type');
        if (is_string($sensorType) && $sensorType !== '' && !array_key_exists($sensorType, ReadingDto::ALLOWED_SENSORS)) {
            throw new ApiException(
                Response::HTTP_UNPROCESSABLE_ENTITY,
                'INVALID_SENSOR_TYPE',
                'Type de capteur inconnu.'
            );
        }

        $from = $this->parseDateQueryParam($request->query->get('from'), 'from');
        $to = $this->parseDateQueryParam($request->query->get('to'), 'to');
        $limit = $request->query->getInt('limit', 50);

        $measurements = $measurementRepository->findByDeviceFiltered(
            $device,
            is_string($sensorType) ? $sensorType : null,
            $from,
            $to,
            $limit
        );

        return $this->json([
            'deviceId' => $device->getId(),
            'deviceName' => $device->getName(),
            'count' => count($measurements),
            'items' => array_map(
                static fn (Measurement $measurement): array => $helper->serializeMeasurement($measurement),
                $measurements
            ),
        ]);
    }

    #[Route('/api/measurements', name: 'api_measurements_latest', methods: ['GET'])]
    public function latest(
        Request $request,
        MeasurementRepository $measurementRepository,
        GreenhouseApiHelper $helper,
    ): JsonResponse {
        $user = $helper->requireAuthenticatedUser($this->getUser());

        $deviceIdParam = $request->query->get('deviceId');
        $deviceId = null;
        if ($deviceIdParam !== null && $deviceIdParam !== '') {
            if (!ctype_digit((string) $deviceIdParam)) {
                throw new ApiException(
                    Response::HTTP_UNPROCESSABLE_ENTITY,
                    'INVALID_DEVICE_ID',
                    'deviceId doit être un entier positif.'
                );
            }
            $deviceId = (int) $deviceIdParam;
            $helper->requireOwnedDevice($deviceId, $user);
        }

        $measurements = $measurementRepository->findLatestPerSensorForUser($user, $deviceId);

        $items = [];
        $bySensor = [];
        foreach ($measurements as $measurement) {
            $serialized = $helper->serializeMeasurement($measurement, true);
            $items[] = $serialized;
            $sensorType = $serialized['sensor'] ?? null;
            if (is_string($sensorType) && !isset($bySensor[$sensorType])) {
                $bySensor[$sensorType] = $serialized;
            }
        }

        return $this->json([
            'count' => count($items),
            'items' => $items,
            'bySensor' => $bySensor,
        ]);
    }

    private function parseDateQueryParam(mixed $raw, string $paramName): ?\DateTimeImmutable
    {
        if (!is_string($raw) || trim($raw) === '') {
            return null;
        }

        try {
            return (new \DateTimeImmutable($raw))->setTimezone(new \DateTimeZone('UTC'));
        } catch (\Exception) {
            throw new ApiException(
                Response::HTTP_UNPROCESSABLE_ENTITY,
                'INVALID_DATE_PARAM',
                sprintf('Paramètre de date "%s" invalide.', $paramName)
            );
        }
    }
}
