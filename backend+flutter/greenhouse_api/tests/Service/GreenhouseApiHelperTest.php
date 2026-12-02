<?php

namespace App\Tests\Service;

use App\Entity\Command;
use App\Entity\Device;
use App\Entity\Measurement;
use App\Entity\Sensor;
use App\Entity\User;
use App\Exception\ApiException;
use App\Repository\DeviceRepository;
use App\Service\DeviceTokenHasher;
use App\Service\GreenhouseApiHelper;
use PHPUnit\Framework\TestCase;

final class GreenhouseApiHelperTest extends TestCase
{
    private function createUserWithId(int $id, string $email): User
    {
        $user = (new User())
            ->setEmail($email)
            ->setFirstName('Test')
            ->setLastName('User')
            ->setPassword('hashed');

        $ref = new \ReflectionProperty(User::class, 'id');
        $ref->setValue($user, $id);

        return $user;
    }

    private function createDeviceWithId(int $id, User $owner): Device
    {
        $device = (new Device())
            ->setUser($owner)
            ->setName('ESP32-Serre-' . $id)
            ->setLocation('Serre Nord')
            ->setApiTokenHash(str_repeat('a', 64))
            ->setIsActive(true);

        $ref = new \ReflectionProperty(Device::class, 'id');
        $ref->setValue($device, $id);

        return $device;
    }

    public function testRequireAuthenticatedUserThrows401WhenNull(): void
    {
        $repo = $this->createStub(DeviceRepository::class);
        $helper = new GreenhouseApiHelper($repo);

        $this->expectException(ApiException::class);
        $this->expectExceptionMessage('Authentification JWT requise.');
        $helper->requireAuthenticatedUser(null);
    }

    public function testRequireOwnedDeviceEnforcesOwnership(): void
    {
        $owner = $this->createUserWithId(1, 'owner@example.com');
        $other = $this->createUserWithId(2, 'other@example.com');
        $device = $this->createDeviceWithId(10, $owner);

        $repo = $this->createStub(DeviceRepository::class);
        $repo->method('find')->willReturnCallback(
            static fn (mixed $id): ?Device => $id === 10 ? $device : null
        );

        $helper = new GreenhouseApiHelper($repo);

        self::assertSame($device, $helper->requireOwnedDevice(10, $owner));

        try {
            $helper->requireOwnedDevice(10, $other);
            self::fail('Expected ApiException 403 for non-owner.');
        } catch (ApiException $e) {
            self::assertSame(403, $e->getStatusCode());
            self::assertSame('FORBIDDEN', $e->getErrorCode());
        }

        try {
            $helper->requireOwnedDevice(999, $owner);
            self::fail('Expected ApiException 404 for missing device.');
        } catch (ApiException $e) {
            self::assertSame(404, $e->getStatusCode());
            self::assertSame('DEVICE_NOT_FOUND', $e->getErrorCode());
        }
    }

    public function testProvisionDefaultSensorsAddsMissingTypesOnly(): void
    {
        $owner = $this->createUserWithId(1, 'owner@example.com');
        $device = $this->createDeviceWithId(1, $owner);

        $existing = (new Sensor())
            ->setType('temperature')
            ->setUnit('°C')
            ->setLabel('Custom Temp');
        $device->addSensor($existing);

        $repo = $this->createStub(DeviceRepository::class);
        $helper = new GreenhouseApiHelper($repo);

        $helper->provisionDefaultSensors($device);

        self::assertCount(4, $device->getSensors());
        $types = array_map(
            static fn (Sensor $s): string => $s->getType(),
            $device->getSensors()->toArray()
        );
        self::assertSame(['temperature', 'air_humidity', 'light', 'soil_moisture'], $types);
    }

    public function testSerializationAndOnlineDetection(): void
    {
        $owner = $this->createUserWithId(1, 'owner@example.com');
        $device = $this->createDeviceWithId(5, $owner);
        $device->touch();

        $sensor = (new Sensor())
            ->setType('soil_moisture')
            ->setUnit('%')
            ->setLabel('Humidité du sol');
        $device->addSensor($sensor);

        $measurement = (new Measurement())
            ->setSensor($sensor)
            ->setValue(58.4)
            ->setMeasuredAt(new \DateTimeImmutable('2026-11-30T08:00:00+00:00'));

        $command = (new Command())
            ->setDevice($device)
            ->setCreatedBy($owner)
            ->setActuator('valve')
            ->setAction('on')
            ->setDurationSeconds(600);

        $repo = $this->createStub(DeviceRepository::class);
        $helper = new GreenhouseApiHelper($repo);

        $deviceData = $helper->serializeDevice($device);
        self::assertSame(5, $deviceData['id']);
        self::assertTrue($deviceData['isOnline']);
        self::assertCount(1, $deviceData['sensors']);

        $measurementData = $helper->serializeMeasurement($measurement, true);
        self::assertSame('soil_moisture', $measurementData['sensor']);
        self::assertSame(58.4, $measurementData['value']);
        self::assertSame(5, $measurementData['deviceId']);

        $commandData = $helper->serializeCommand($command);
        self::assertSame('valve', $commandData['actuator']);
        self::assertSame('on', $commandData['action']);
        self::assertSame(600, $commandData['durationSeconds']);
        self::assertSame('pending', $commandData['status']);
    }

    public function testDeviceTokenHasherGenerates64HexAndHashes(): void
    {
        $hasher = new DeviceTokenHasher();
        $token = $hasher->generateToken();

        self::assertSame(64, strlen($token));
        self::assertSame(hash('sha256', $token), $hasher->hash('  ' . $token . '  '));
    }
}
