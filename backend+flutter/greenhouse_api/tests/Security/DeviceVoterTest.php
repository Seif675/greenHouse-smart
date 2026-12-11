<?php

namespace App\Tests\Security;

use App\Entity\Device;
use App\Entity\User;
use App\Security\Voter\DeviceVoter;
use PHPUnit\Framework\TestCase;
use Symfony\Component\Security\Core\Authentication\Token\UsernamePasswordToken;
use Symfony\Component\Security\Core\Authorization\Voter\VoterInterface;

final class DeviceVoterTest extends TestCase
{
    private function user(int $id): User
    {
        $u = new User();
        (new \ReflectionProperty(User::class, 'id'))->setValue($u, $id);
        $u->setEmail("u$id@test.tn");

        return $u;
    }

    public function testOwnerIsGrantedAndOtherUserIsDenied(): void
    {
        $owner = $this->user(1);
        $device = (new Device())->setUser($owner)->setName('Serre');
        $voter = new DeviceVoter();

        $ownerToken = new UsernamePasswordToken($owner, 'api', ['ROLE_USER']);
        $otherToken = new UsernamePasswordToken($this->user(2), 'api', ['ROLE_USER']);

        self::assertSame(VoterInterface::ACCESS_GRANTED, $voter->vote($ownerToken, $device, [DeviceVoter::VIEW]));
        self::assertSame(VoterInterface::ACCESS_GRANTED, $voter->vote($ownerToken, $device, [DeviceVoter::EDIT]));
        self::assertSame(VoterInterface::ACCESS_DENIED, $voter->vote($otherToken, $device, [DeviceVoter::VIEW]));
        self::assertSame(VoterInterface::ACCESS_ABSTAIN, $voter->vote($ownerToken, $device, ['AUTRE_DROIT']));
    }

    public function testInactiveDeviceRefusesCommands(): void
    {
        $owner = $this->user(1);
        $device = (new Device())->setUser($owner)->setName('Serre')->setIsActive(false);
        $token = new UsernamePasswordToken($owner, 'api', ['ROLE_USER']);

        self::assertSame(VoterInterface::ACCESS_DENIED, (new DeviceVoter())->vote($token, $device, [DeviceVoter::COMMAND]));
        self::assertSame(VoterInterface::ACCESS_GRANTED, (new DeviceVoter())->vote($token, $device, [DeviceVoter::VIEW]));
    }
}
