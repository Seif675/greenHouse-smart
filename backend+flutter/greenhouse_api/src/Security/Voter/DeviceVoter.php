<?php

namespace App\Security\Voter;

use App\Entity\Device;
use App\Entity\User;
use Symfony\Component\Security\Core\Authentication\Token\TokenInterface;
use Symfony\Component\Security\Core\Authorization\Voter\Vote;
use Symfony\Component\Security\Core\Authorization\Voter\Voter;

/**
 * Autorisation par Voter : un utilisateur n'accède qu'aux serres (appareils) qui lui appartiennent.
 *
 * @extends Voter<string, Device>
 */
final class DeviceVoter extends Voter
{
    public const VIEW = 'DEVICE_VIEW';
    public const EDIT = 'DEVICE_EDIT';
    public const COMMAND = 'DEVICE_COMMAND';

    protected function supports(string $attribute, mixed $subject): bool
    {
        return in_array($attribute, [self::VIEW, self::EDIT, self::COMMAND], true) && $subject instanceof Device;
    }

    protected function voteOnAttribute(string $attribute, mixed $subject, TokenInterface $token, ?Vote $vote = null): bool
    {
        $user = $token->getUser();
        if (!$user instanceof User) {
            return false;
        }

        /** @var Device $subject */
        $owner = $subject->getUser();
        $isOwner = $owner !== null && $owner->getId() === $user->getId();

        // Une serre désactivée reste consultable par son propriétaire mais ne reçoit plus de commandes.
        return match ($attribute) {
            self::COMMAND => $isOwner && $subject->isActive(),
            default => $isOwner,
        };
    }
}
