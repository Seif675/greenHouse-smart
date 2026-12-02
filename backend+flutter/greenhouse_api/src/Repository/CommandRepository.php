<?php

namespace App\Repository;

use App\Entity\Command;
use App\Entity\Device;
use Doctrine\Bundle\DoctrineBundle\Repository\ServiceEntityRepository;
use Doctrine\Persistence\ManagerRegistry;

/**
 * @extends ServiceEntityRepository<Command>
 */
class CommandRepository extends ServiceEntityRepository
{
    public function __construct(ManagerRegistry $registry)
    {
        parent::__construct($registry, Command::class);
    }

    /**
     * Marque « expired » les commandes en attente trop anciennes : un ESP32
     * resté hors ligne ne doit pas exécuter un ordre obsolète à son retour.
     */
    public function expireStalePending(Device $device, int $ttlSeconds): int
    {
        return $this->createQueryBuilder('c')
            ->update()
            ->set('c.status', ':expired')
            ->where('c.device = :device')
            ->andWhere('c.status = :pending')
            ->andWhere('c.createdAt < :limit')
            ->setParameter('expired', 'expired')
            ->setParameter('pending', 'pending')
            ->setParameter('device', $device)
            ->setParameter('limit', new \DateTimeImmutable(sprintf('-%d seconds', $ttlSeconds)))
            ->getQuery()
            ->execute();
    }

    /**
     * Retourne les commandes d'un appareil, filtrées optionnellement par statut.
     * En mode 'pending', les commandes sont triées FIFO pour l'ESP32.
     *
     * @return Command[]
     */
    public function findByDeviceAndStatus(
        Device $device,
        ?string $status = null,
        int $limit = 50,
    ): array {
        $qb = $this->createQueryBuilder('c')
            ->andWhere('c.device = :device')
            ->setParameter('device', $device);

        if ($status !== null && $status !== '') {
            $qb->andWhere('c.status = :status')
                ->setParameter('status', $status);
        }

        $direction = $status === 'pending' ? 'ASC' : 'DESC';

        return $qb
            ->orderBy('c.createdAt', $direction)
            ->addOrderBy('c.id', $direction)
            ->setMaxResults(min(max($limit, 1), 200))
            ->getQuery()
            ->getResult();
    }
}
