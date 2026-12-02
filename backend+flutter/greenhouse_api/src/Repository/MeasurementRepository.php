<?php

namespace App\Repository;

use App\Entity\Device;
use App\Entity\Measurement;
use App\Entity\User;
use Doctrine\Bundle\DoctrineBundle\Repository\ServiceEntityRepository;
use Doctrine\Persistence\ManagerRegistry;

/**
 * @extends ServiceEntityRepository<Measurement>
 */
class MeasurementRepository extends ServiceEntityRepository
{
    public function __construct(ManagerRegistry $registry)
    {
        parent::__construct($registry, Measurement::class);
    }

    /**
     * Retourne l'historique des mesures d'un appareil avec filtres optionnels.
     *
     * @return Measurement[]
     */
    public function findByDeviceFiltered(
        Device $device,
        ?string $sensorType = null,
        ?\DateTimeImmutable $from = null,
        ?\DateTimeImmutable $to = null,
        int $limit = 100,
    ): array {
        $qb = $this->createQueryBuilder('m')
            ->innerJoin('m.sensor', 's')
            ->addSelect('s')
            ->andWhere('s.device = :device')
            ->setParameter('device', $device);

        if ($sensorType !== null && $sensorType !== '') {
            $qb->andWhere('s.type = :sensorType')
                ->setParameter('sensorType', $sensorType);
        }

        if ($from !== null) {
            $qb->andWhere('m.measuredAt >= :from')
                ->setParameter('from', $from);
        }

        if ($to !== null) {
            $qb->andWhere('m.measuredAt <= :to')
                ->setParameter('to', $to);
        }

        return $qb
            ->orderBy('m.measuredAt', 'DESC')
            ->addOrderBy('m.id', 'DESC')
            ->setMaxResults(min(max($limit, 1), 500))
            ->getQuery()
            ->getResult();
    }

    /**
     * Retourne la dernière mesure connue par capteur pour les appareils de l'utilisateur.
     *
     * @return Measurement[]
     */
    public function findLatestPerSensorForUser(User $user, ?int $deviceId = null): array
    {
        $qb = $this->createQueryBuilder('m')
            ->innerJoin('m.sensor', 's')
            ->addSelect('s')
            ->innerJoin('s.device', 'd')
            ->addSelect('d')
            ->andWhere('d.user = :user')
            ->andWhere(
                'm.measuredAt = (SELECT MAX(m2.measuredAt) FROM App\Entity\Measurement m2 WHERE m2.sensor = s)'
            )
            ->setParameter('user', $user);

        if ($deviceId !== null) {
            $qb->andWhere('d.id = :deviceId')
                ->setParameter('deviceId', $deviceId);
        }

        return $qb
            ->orderBy('d.id', 'ASC')
            ->addOrderBy('s.type', 'ASC')
            ->getQuery()
            ->getResult();
    }
}
