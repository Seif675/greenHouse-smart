<?php

namespace App\Controller\Api;

use App\Dto\CreateCommandDto;
use App\Dto\UpdateCommandStatusDto;
use App\Entity\Command;
use App\Entity\Device;
use App\Exception\ApiException;
use App\Repository\CommandRepository;
use App\Service\DeviceTokenAuthenticator;
use App\Service\GreenhouseApiHelper;
use Doctrine\ORM\EntityManagerInterface;
use Symfony\Bundle\FrameworkBundle\Controller\AbstractController;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\HttpKernel\Attribute\MapRequestPayload;
use Symfony\Component\Routing\Attribute\Route;

final class CommandController extends AbstractController
{
    public const IRRIGATION_ACTUATORS = ['pump', 'valve'];
    public const DEFAULT_IRRIGATION_SECONDS = 600;
    public const MAX_IRRIGATION_SECONDS = 1800;
    /** Une commande restée « pending » plus longtemps est marquée « expired ». */
    public const PENDING_TTL_SECONDS = 600;

    #[Route('/api/devices/{id<\d+>}/commands', name: 'api_commands_create', methods: ['POST'])]
    public function create(
        int $id,
        #[MapRequestPayload] CreateCommandDto $dto,
        EntityManagerInterface $entityManager,
        GreenhouseApiHelper $helper,
    ): JsonResponse {
        $user = $helper->requireAuthenticatedUser($this->getUser());
        $device = $helper->requireOwnedDevice($id, $user);

        if (!$device->isActive()) {
            throw new ApiException(
                Response::HTTP_CONFLICT,
                'DEVICE_INACTIVE',
                'Cet appareil est désactivé.'
            );
        }

        // ENF4 : l'arrosage ne doit jamais durer plus de 30 minutes sans confirmation.
        $duration = $dto->durationSeconds;
        if ($dto->action === 'on' && in_array($dto->actuator, self::IRRIGATION_ACTUATORS, true)) {
            $duration ??= self::DEFAULT_IRRIGATION_SECONDS;
            if ($duration > self::MAX_IRRIGATION_SECONDS) {
                throw new ApiException(
                    Response::HTTP_UNPROCESSABLE_ENTITY,
                    'DURATION_TOO_LONG',
                    sprintf('L\'arrosage est limité à %d minutes.', self::MAX_IRRIGATION_SECONDS / 60)
                );
            }
        }

        $command = (new Command())
            ->setDevice($device)
            ->setCreatedBy($user)
            ->setActuator($dto->actuator)
            ->setAction($dto->action)
            ->setDurationSeconds($duration)
            ->setValue($dto->value)
            ->setStatus('pending');

        $entityManager->persist($command);
        $entityManager->flush();

        return $this->json(
            $helper->serializeCommand($command),
            Response::HTTP_CREATED
        );
    }

    /**
     * Accessible par l'ESP32 via `X-Device-Token` (?status=pending)
     * et par l'application Flutter via JWT.
     */
    #[Route('/api/devices/{id<\d+>}/commands', name: 'api_commands_list', methods: ['GET'])]
    public function list(
        int $id,
        Request $request,
        CommandRepository $commandRepository,
        DeviceTokenAuthenticator $deviceAuthenticator,
        EntityManagerInterface $entityManager,
        GreenhouseApiHelper $helper,
    ): JsonResponse {
        $device = $this->resolveDeviceForRead(
            $id,
            $request,
            $deviceAuthenticator,
            $entityManager,
            $helper
        );

        $status = $request->query->get('status');
        if ($status !== null && $status !== '' && !in_array($status, ['pending', 'executed', 'failed', 'expired'], true)) {
            throw new ApiException(
                Response::HTTP_UNPROCESSABLE_ENTITY,
                'INVALID_STATUS_FILTER',
                'Filtre status invalide.'
            );
        }

        $commandRepository->expireStalePending($device, self::PENDING_TTL_SECONDS);

        $limit = $request->query->getInt('limit', 50);
        $commands = $commandRepository->findByDeviceAndStatus(
            $device,
            is_string($status) ? $status : null,
            $limit
        );

        return $this->json([
            'deviceId' => $device->getId(),
            'count' => count($commands),
            'items' => array_map(
                static fn (Command $command): array => $helper->serializeCommand($command),
                $commands
            ),
        ]);
    }

    #[Route('/api/commands/{id<\d+>}', name: 'api_commands_show', methods: ['GET'])]
    public function show(
        int $id,
        Request $request,
        CommandRepository $commandRepository,
        DeviceTokenAuthenticator $deviceAuthenticator,
        GreenhouseApiHelper $helper,
    ): JsonResponse {
        $command = $this->findCommandOrFail($id, $commandRepository);
        $device = $command->getDevice();

        if ($request->headers->has('X-Device-Token')) {
            $deviceAuthenticator->authenticate($request, $device?->getId());
        } else {
            $helper->requireOwnedDevice((int) $device?->getId(), $this->getUser());
        }

        return $this->json($helper->serializeCommand($command));
    }

    #[Route('/api/commands/{id<\d+>}', name: 'api_commands_update', methods: ['PATCH'])]
    public function updateStatus(
        int $id,
        Request $request,
        #[MapRequestPayload] UpdateCommandStatusDto $dto,
        CommandRepository $commandRepository,
        DeviceTokenAuthenticator $deviceAuthenticator,
        EntityManagerInterface $entityManager,
        GreenhouseApiHelper $helper,
    ): JsonResponse {
        $command = $this->findCommandOrFail($id, $commandRepository);
        $device = $command->getDevice();

        $authenticatedDevice = $deviceAuthenticator->authenticate($request, $device?->getId());

        if ($command->getStatus() !== 'pending') {
            throw new ApiException(
                Response::HTTP_CONFLICT,
                'COMMAND_ALREADY_FINALIZED',
                sprintf('La commande #%d a déjà le statut "%s".', $id, $command->getStatus())
            );
        }

        $executedAt = new \DateTimeImmutable('now', new \DateTimeZone('UTC'));
        if ($dto->executedAt !== null && trim($dto->executedAt) !== '') {
            try {
                $executedAt = (new \DateTimeImmutable($dto->executedAt))
                    ->setTimezone(new \DateTimeZone('UTC'));
            } catch (\Exception) {
                throw new ApiException(
                    Response::HTTP_UNPROCESSABLE_ENTITY,
                    'INVALID_EXECUTED_AT',
                    'Format de date executedAt invalide.'
                );
            }
        }

        $command->setStatus($dto->status);
        $command->setExecutedAt($executedAt);
        $authenticatedDevice->touch();

        $entityManager->flush();

        return $this->json($helper->serializeCommand($command));
    }

    private function resolveDeviceForRead(
        int $deviceId,
        Request $request,
        DeviceTokenAuthenticator $deviceAuthenticator,
        EntityManagerInterface $entityManager,
        GreenhouseApiHelper $helper,
    ): Device {
        if ($request->headers->has('X-Device-Token')) {
            $device = $deviceAuthenticator->authenticate($request, $deviceId);
            $device->touch();
            $entityManager->flush();

            return $device;
        }

        return $helper->requireOwnedDevice($deviceId, $this->getUser());
    }

    private function findCommandOrFail(int $id, CommandRepository $commandRepository): Command
    {
        $command = $commandRepository->find($id);
        if (!$command instanceof Command) {
            throw new ApiException(
                Response::HTTP_NOT_FOUND,
                'COMMAND_NOT_FOUND',
                sprintf('Commande #%d introuvable.', $id)
            );
        }

        return $command;
    }
}
