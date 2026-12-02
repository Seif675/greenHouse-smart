<?php

namespace App\Service;

use App\Entity\RefreshToken;
use App\Entity\User;
use App\Repository\RefreshTokenRepository;
use Doctrine\ORM\EntityManagerInterface;

/**
 * Crée et consomme les jetons de rafraîchissement (usage unique, 30 jours).
 */
final class RefreshTokenManager
{
    public const TTL_DAYS = 30;

    public function __construct(
        private readonly EntityManagerInterface $entityManager,
        private readonly RefreshTokenRepository $repository,
    ) {
    }

    /** Crée un nouveau jeton et renvoie sa valeur en clair (transmise une seule fois). */
    public function create(User $user): string
    {
        $plain = bin2hex(random_bytes(32));
        $token = new RefreshToken(
            $user,
            hash('sha256', $plain),
            new \DateTimeImmutable(sprintf('+%d days', self::TTL_DAYS))
        );

        $this->entityManager->persist($token);
        $this->entityManager->flush();

        return $plain;
    }

    /** Consomme un jeton : le supprime et renvoie son utilisateur, ou null s'il est invalide ou expiré. */
    public function consume(string $plain): ?User
    {
        $plain = trim($plain);
        if ($plain === '') {
            return null;
        }

        $token = $this->repository->findOneBy(['tokenHash' => hash('sha256', $plain)]);
        if (!$token instanceof RefreshToken) {
            return null;
        }

        $user = $token->getUser();
        $expired = $token->isExpired();

        $this->entityManager->remove($token);
        $this->entityManager->flush();

        return $expired ? null : $user;
    }
}
