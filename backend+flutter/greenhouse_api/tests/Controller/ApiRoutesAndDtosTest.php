<?php

namespace App\Tests\Controller;

use App\Dto\CreateCommandDto;
use App\Dto\CreateDeviceDto;
use App\Dto\UpdateCommandStatusDto;
use Symfony\Bundle\FrameworkBundle\Test\KernelTestCase;
use Symfony\Component\Routing\RouterInterface;
use Symfony\Component\Validator\Validator\ValidatorInterface;

final class ApiRoutesAndDtosTest extends KernelTestCase
{
    public function testAllGreenhouseRoutesAreRegistered(): void
    {
        self::bootKernel();
        /** @var RouterInterface $router */
        $router = self::getContainer()->get(RouterInterface::class);
        $routes = $router->getRouteCollection();

        $expectedRoutes = [
            'api_health',
            'api_devices_index',
            'api_devices_show',
            'api_devices_create',
            'api_devices_update',
            'api_devices_delete',
            'api_devices_regenerate_token',
            'api_measurements_ingest',
            'api_device_measurements_list',
            'api_measurements_latest',
            'api_commands_create',
            'api_commands_list',
            'api_commands_show',
            'api_commands_update',
            'api_login',
            'api_token_refresh',
            'api_me',
            'api_forgot_password',
            'api_verify_reset_code',
            'api_reset_password',
        ];

        foreach ($expectedRoutes as $name) {
            self::assertNotNull(
                $routes->get($name),
                sprintf('La route "%s" doit être enregistrée.', $name)
            );
        }
    }

    public function testCreateCommandDtoValidationEnforcesActuatorActionAndDuration(): void
    {
        self::bootKernel();
        /** @var ValidatorInterface $validator */
        $validator = self::getContainer()->get(ValidatorInterface::class);

        $valid = new CreateCommandDto();
        $valid->actuator = 'valve';
        $valid->action = 'on';
        $valid->durationSeconds = 300;
        self::assertCount(0, $validator->validate($valid));

        $invalid = new CreateCommandDto();
        $invalid->actuator = 'unknown_actuator';
        $invalid->action = 'toggle';
        $invalid->durationSeconds = 0;
        self::assertGreaterThanOrEqual(3, count($validator->validate($invalid)));
    }

    public function testCreateDeviceAndUpdateCommandDtosValidation(): void
    {
        self::bootKernel();
        /** @var ValidatorInterface $validator */
        $validator = self::getContainer()->get(ValidatorInterface::class);

        $deviceDto = new CreateDeviceDto();
        $deviceDto->name = 'ESP32-Serre-1';
        $deviceDto->location = 'Serre Principale';
        self::assertCount(0, $validator->validate($deviceDto));

        $statusDto = new UpdateCommandStatusDto();
        $statusDto->status = 'executed';
        self::assertCount(0, $validator->validate($statusDto));

        $badStatus = new UpdateCommandStatusDto();
        $badStatus->status = 'pending';
        self::assertGreaterThan(0, count($validator->validate($badStatus)));
    }
}
