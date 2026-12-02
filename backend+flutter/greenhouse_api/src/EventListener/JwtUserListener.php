<?php

namespace App\EventListener;

use App\Entity\User;
use App\Service\RefreshTokenManager;
use Lexik\Bundle\JWTAuthenticationBundle\Event\AuthenticationSuccessEvent;

/**
 * Enrichit la réponse de connexion (POST /api/login ou /auth) :
 * { token, refreshToken, id, firstName, lastName, email }.
 */
class JwtUserListener
{
    public function __construct(
        private readonly RefreshTokenManager $refreshTokenManager,
    ) {
    }

    public function onAuthenticationSuccess(AuthenticationSuccessEvent $event): void
    {
        $data = $event->getData();
        $user = $event->getUser();

        if (!$user instanceof User) {
            return;
        }

        $data['refreshToken'] = $this->refreshTokenManager->create($user);
        $data['id'] = $user->getId();
        $data['firstName'] = $user->getFirstName();
        $data['lastName'] = $user->getLastName();
        $data['email'] = $user->getEmail();

        $event->setData($data);
    }
}
