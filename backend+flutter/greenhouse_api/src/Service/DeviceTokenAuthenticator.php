<?php

namespace App\Service;

use App\Entity\Device;
use App\Exception\ApiException;
use App\Repository\DeviceRepository;
use Symfony\Component\HttpFoundation\Request;

final class DeviceTokenAuthenticator
{
    public function __construct(
        private readonly DeviceRepository $deviceRepository,
        private readonly DeviceTokenHasher $tokenHasher,
    ) {
    }

    public function authenticate(Request $request, ?int $expectedDeviceId = null): Device
    {
        $plainToken = trim((string) $request->headers->get('X-Device-Token', ''));
        if ($plainToken === '') {
            throw new ApiException(401, 'TOKEN_MISSING', 'Header X-Device-Token manquant.');
        }

        $device = $this->deviceRepository->findOneBy([
            'apiTokenHash' => $this->tokenHasher->hash($plainToken),
        ]);

        if ($device === null) {
            throw new ApiException(401, 'INVALID_TOKEN', 'Token appareil invalide.');
        }

        if (!$device->isActive()) {
            throw new ApiException(403, 'DEVICE_INACTIVE', 'Cet appareil est desactive.');
        }

        if ($expectedDeviceId !== null && $device->getId() !== $expectedDeviceId) {
            throw new ApiException(403, 'DEVICE_MISMATCH', 'Le deviceId ne correspond pas au token fourni.');
        }

        return $device;
    }
}
