<?php

namespace App\Controller\Api;

use App\Entity\Device;
use App\Entity\PlantDiagnosis;
use App\Exception\ApiException;
use App\Repository\MeasurementRepository;
use App\Repository\PlantDiagnosisRepository;
use App\Service\DeviceTokenAuthenticator;
use App\Service\GreenhouseApiHelper;
use App\Service\PlantDiseaseClassifier;
use Doctrine\ORM\EntityManagerInterface;
use Symfony\Bundle\FrameworkBundle\Controller\AbstractController;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\Routing\Attribute\Route;
use Symfony\Component\Serializer\Normalizer\NormalizerInterface;

/**
 * Diagnostic IA des feuilles : l'ESP32-CAM (jeton appareil) ou l'application (JWT)
 * envoie une photo, le serveur l'analyse avec le modèle et garde le résultat.
 */
final class DiagnosisController extends AbstractController
{
    private const MAX_IMAGE_BYTES = 2 * 1024 * 1024;
    private const ALLOWED_MIME = ['image/jpeg', 'image/png'];

    public function __construct(
        private readonly NormalizerInterface $normalizer,
    ) {
    }

    #[Route('/api/devices/{id<\d+>}/diagnoses', name: 'api_diagnoses_create', methods: ['POST'])]
    public function create(
        int $id,
        Request $request,
        DeviceTokenAuthenticator $deviceAuthenticator,
        GreenhouseApiHelper $helper,
        PlantDiseaseClassifier $classifier,
        PlantDiagnosisRepository $diagnosisRepository,
        MeasurementRepository $measurementRepository,
        EntityManagerInterface $entityManager,
    ): JsonResponse {
        if ($request->headers->has('X-Device-Token')) {
            $device = $deviceAuthenticator->authenticate($request, $id);
            $device->touch();
            $source = 'esp32cam';
        } else {
            $device = $helper->requireOwnedDevice($id, $this->getUser());
            $source = 'app';
        }

        [$bytes, $mimeType] = $this->readImage($request);

        $diagnosis = (new PlantDiagnosis())
            ->setDevice($device)
            ->setSource($source)
            ->setMimeType($mimeType)
            ->setImageBytes($bytes)
            ->applyResult($classifier->classify($bytes));

        $entityManager->wrapInTransaction(function () use ($entityManager, $diagnosis, $diagnosisRepository, $device): void {
            $entityManager->persist($diagnosis);
            $entityManager->flush();
            $diagnosisRepository->pruneOld($device);
        });

        return $this->json(
            $this->serialize($diagnosis) + ['context' => $this->greenhouseContext($device, $diagnosis, $measurementRepository)],
            Response::HTTP_CREATED
        );
    }

    #[Route('/api/devices/{id<\d+>}/diagnoses', name: 'api_diagnoses_list', methods: ['GET'])]
    public function list(
        int $id,
        Request $request,
        GreenhouseApiHelper $helper,
        PlantDiagnosisRepository $diagnosisRepository,
        MeasurementRepository $measurementRepository,
    ): JsonResponse {
        $device = $helper->requireOwnedDevice($id, $this->getUser());
        $items = $diagnosisRepository->findLatestForDevice($device, $request->query->getInt('limit', 20));

        return $this->json([
            'deviceId' => $device->getId(),
            'model' => 'MobileNetV2 PlantVillage (38 classes)',
            'count' => count($items),
            'context' => $items !== [] ? $this->greenhouseContext($device, $items[0], $measurementRepository) : null,
            'items' => array_map(fn (PlantDiagnosis $d): array => $this->serialize($d), $items),
        ]);
    }

    #[Route('/api/diagnoses/{id<\d+>}/image', name: 'api_diagnoses_image', methods: ['GET'])]
    public function image(
        int $id,
        GreenhouseApiHelper $helper,
        PlantDiagnosisRepository $diagnosisRepository,
    ): Response {
        $diagnosis = $diagnosisRepository->find($id);
        if (!$diagnosis instanceof PlantDiagnosis) {
            throw new ApiException(Response::HTTP_NOT_FOUND, 'DIAGNOSIS_NOT_FOUND', sprintf('Diagnostic #%d introuvable.', $id));
        }
        $helper->requireOwnedDevice((int) $diagnosis->getDeviceId(), $this->getUser());

        return new Response($diagnosis->getImageBytes(), 200, [
            'Content-Type' => $diagnosis->getMimeType(),
            'Cache-Control' => 'private, max-age=86400',
        ]);
    }

    /**
     * Accepte le corps brut (ESP32-CAM : Content-Type image/jpeg) ou un formulaire multipart (champ « image »).
     *
     * @return array{0: string, 1: string}
     */
    private function readImage(Request $request): array
    {
        $file = $request->files->get('image');
        if ($file !== null) {
            $bytes = (string) file_get_contents($file->getPathname());
        } else {
            $bytes = (string) $request->getContent();
        }

        if ($bytes === '') {
            throw new ApiException(Response::HTTP_BAD_REQUEST, 'IMAGE_MISSING', 'Aucune image reçue (corps image/jpeg ou champ multipart « image »).');
        }
        if (strlen($bytes) > self::MAX_IMAGE_BYTES) {
            throw new ApiException(Response::HTTP_REQUEST_ENTITY_TOO_LARGE, 'IMAGE_TOO_LARGE', 'Image trop lourde (2 Mo maximum).');
        }

        $mimeType = (new \finfo(\FILEINFO_MIME_TYPE))->buffer($bytes) ?: '';
        if (!in_array($mimeType, self::ALLOWED_MIME, true)) {
            throw new ApiException(Response::HTTP_UNSUPPORTED_MEDIA_TYPE, 'INVALID_IMAGE', 'Format non supporté : JPEG ou PNG attendu.');
        }

        return [$bytes, $mimeType];
    }

    /**
     * @return array<string, mixed>
     */
    private function serialize(PlantDiagnosis $diagnosis): array
    {
        $data = $this->normalizer->normalize($diagnosis, 'json', [
            'groups' => ['diagnosis:read'],
            'datetime_format' => \DateTimeInterface::ATOM,
        ]);
        $data['imageUrl'] = sprintf('/api/diagnoses/%d/image', $diagnosis->getId());

        return $data;
    }

    /**
     * Croise le diagnostic de la photo avec les capteurs de la serre :
     * le manque d'eau se voit mieux avec le capteur d'humidité du sol qu'avec une photo.
     *
     * @return array<string, mixed>
     */
    private function greenhouseContext(Device $device, PlantDiagnosis $diagnosis, MeasurementRepository $measurementRepository): array
    {
        $latest = [];
        $owner = $device->getUser();
        if ($owner !== null) {
            foreach ($measurementRepository->findLatestPerSensorForUser($owner, $device->getId()) as $measurement) {
                $latest[$measurement->getSensor()?->getType()] = $measurement->getValue();
            }
        }

        $soil = $latest['soil_moisture'] ?? null;
        $air = $latest['air_humidity'] ?? null;
        $tips = [];

        if ($soil !== null && $soil < 30) {
            $tips[] = sprintf('Sol sec (%.0f %%) : arrosage conseillé.', $soil);
        } elseif ($soil !== null && $soil > 85) {
            $tips[] = sprintf('Sol très humide (%.0f %%) : réduire l\'arrosage, risque de pourriture des racines.', $soil);
        }
        if ($air !== null && $air > 85 && !$diagnosis->isHealthy()) {
            $tips[] = sprintf('Air très humide (%.0f %%) : il favorise les champignons, aérer la serre (ventilateur, ouvrants).', $air);
        }

        return [
            'soilMoisture' => $soil,
            'airHumidity' => $air,
            'temperature' => $latest['temperature'] ?? null,
            'tips' => $tips,
        ];
    }
}
