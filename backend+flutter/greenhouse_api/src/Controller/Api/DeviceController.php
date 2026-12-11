<?php

namespace App\Controller\Api;

use App\Dto\CreateDeviceDto;
use App\Dto\UpdateDeviceDto;
use App\Entity\Device;
use App\Repository\DeviceRepository;
use App\Service\DeviceTokenHasher;
use App\Security\Voter\DeviceVoter;
use App\Service\GreenhouseApiHelper;
use Doctrine\ORM\EntityManagerInterface;
use Symfony\Bundle\FrameworkBundle\Controller\AbstractController;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\HttpKernel\Attribute\MapRequestPayload;
use Symfony\Component\Routing\Attribute\Route;
use Symfony\Component\Security\Http\Attribute\IsGranted;

#[Route('/api/devices')]
#[IsGranted('ROLE_USER')]
final class DeviceController extends AbstractController
{
    #[Route('', name: 'api_devices_index', methods: ['GET'])]
    public function index(
        DeviceRepository $deviceRepository,
        GreenhouseApiHelper $helper,
    ): JsonResponse {
        $user = $helper->requireAuthenticatedUser($this->getUser());
        $devices = $deviceRepository->findByUserWithSensors($user);

        return $this->json([
            'count' => count($devices),
            'items' => array_map(
                static fn (Device $device): array => $helper->serializeDevice($device),
                $devices
            ),
        ]);
    }

    #[Route('/{id<\d+>}', name: 'api_devices_show', methods: ['GET'])]
    public function show(int $id, GreenhouseApiHelper $helper): JsonResponse
    {
        $device = $helper->requireOwnedDevice($id, $this->getUser());

        return $this->json($helper->serializeDevice($device));
    }

    #[Route('', name: 'api_devices_create', methods: ['POST'])]
    public function create(
        #[MapRequestPayload] CreateDeviceDto $dto,
        DeviceTokenHasher $tokenHasher,
        EntityManagerInterface $entityManager,
        GreenhouseApiHelper $helper,
    ): JsonResponse {
        $user = $helper->requireAuthenticatedUser($this->getUser());

        $plainToken = $tokenHasher->generateToken();
        $device = (new Device())
            ->setUser($user)
            ->setName(trim($dto->name))
            ->setLocation($dto->location !== null ? trim($dto->location) : null)
            ->setApiTokenHash($tokenHasher->hash($plainToken))
            ->setIsActive($dto->isActive ?? true);

        $helper->provisionDefaultSensors($device);

        $entityManager->persist($device);
        $entityManager->flush();

        $payload = $helper->serializeDevice($device);
        // Renvoyé une seule fois à la création pour flasher l'ESP32
        $payload['apiToken'] = $plainToken;

        return $this->json($payload, Response::HTTP_CREATED);
    }

    #[Route('/{id<\d+>}', name: 'api_devices_update', methods: ['PUT'])]
    public function update(
        int $id,
        #[MapRequestPayload] UpdateDeviceDto $dto,
        EntityManagerInterface $entityManager,
        GreenhouseApiHelper $helper,
    ): JsonResponse {
        $device = $helper->requireOwnedDevice($id, $this->getUser(), DeviceVoter::EDIT);

        if ($dto->name !== null) {
            $device->setName(trim($dto->name));
        }

        if ($dto->location !== null) {
            $trimmed = trim($dto->location);
            $device->setLocation($trimmed === '' ? null : $trimmed);
        }

        if ($dto->isActive !== null) {
            $device->setIsActive($dto->isActive);
        }

        $entityManager->flush();

        return $this->json($helper->serializeDevice($device));
    }

    #[Route('/{id<\d+>}', name: 'api_devices_delete', methods: ['DELETE'])]
    public function delete(
        int $id,
        EntityManagerInterface $entityManager,
        GreenhouseApiHelper $helper,
    ): Response {
        $device = $helper->requireOwnedDevice($id, $this->getUser(), DeviceVoter::EDIT);

        $entityManager->remove($device);
        $entityManager->flush();

        return new Response(null, Response::HTTP_NO_CONTENT);
    }

    #[Route('/{id<\d+>}/regenerate-token', name: 'api_devices_regenerate_token', methods: ['POST'])]
    public function regenerateToken(
        int $id,
        DeviceTokenHasher $tokenHasher,
        EntityManagerInterface $entityManager,
        GreenhouseApiHelper $helper,
    ): JsonResponse {
        $device = $helper->requireOwnedDevice($id, $this->getUser(), DeviceVoter::EDIT);

        $plainToken = $tokenHasher->generateToken();
        $device->setApiTokenHash($tokenHasher->hash($plainToken));
        $entityManager->flush();

        return $this->json([
            'id' => $device->getId(),
            'apiToken' => $plainToken,
        ]);
    }
}
