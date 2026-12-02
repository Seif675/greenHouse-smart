<?php

namespace App\Service;

final class DeviceTokenHasher
{
    public function generateToken(): string
    {
        return bin2hex(random_bytes(32));
    }

    public function hash(string $plainToken): string
    {
        return hash('sha256', trim($plainToken));
    }
}
