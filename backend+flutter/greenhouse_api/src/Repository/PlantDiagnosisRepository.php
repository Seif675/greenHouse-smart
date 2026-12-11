<?php

namespace App\Repository;

use App\Entity\Device;
use App\Entity\PlantDiagnosis;
use Doctrine\Bundle\DoctrineBundle\Repository\ServiceEntityRepository;
use Doctrine\Persistence\ManagerRegistry;

/**
 * @extends ServiceEntityRepository<PlantDiagnosis>
 */
class PlantDiagnosisRepository extends ServiceEntityRepository
{
    /** Nombre de photos gardées par serre (la base Render gratuite est limitée à 1 Go). */
    public const MAX_PER_DEVICE = 50;

    public function __construct(ManagerRegistry $registry)
    {
        parent::__construct($registry, PlantDiagnosis::class);
    }

    /**
     * @return PlantDiagnosis[]
     */
    public function findLatestForDevice(Device $device, int $limit = 20): array
    {
        return $this->createQueryBuilder('p')
            ->andWhere('p.device = :device')
            ->setParameter('device', $device)
            ->orderBy('p.createdAt', 'DESC')
            ->addOrderBy('p.id', 'DESC')
            ->setMaxResults(max(1, min($limit, self::MAX_PER_DEVICE)))
            ->getQuery()
            ->getResult();
    }

    /** Supprime les photos les plus anciennes au-delà de MAX_PER_DEVICE. */
    public function pruneOld(Device $device): void
    {
        $keep = $this->createQueryBuilder('p')
            ->select('p.id')
            ->andWhere('p.device = :device')
            ->setParameter('device', $device)
            ->orderBy('p.createdAt', 'DESC')
            ->addOrderBy('p.id', 'DESC')
            ->setMaxResults(self::MAX_PER_DEVICE)
            ->getQuery()
            ->getSingleColumnResult();

        if (count($keep) < self::MAX_PER_DEVICE) {
            return;
        }

        $this->createQueryBuilder('p')
            ->delete()
            ->andWhere('p.device = :device')
            ->andWhere('p.id NOT IN (:keep)')
            ->setParameter('device', $device)
            ->setParameter('keep', $keep)
            ->getQuery()
            ->execute();
    }
}
