<?php

namespace App\Repository;

use App\Entity\Device;
use App\Entity\User;
use Doctrine\Bundle\DoctrineBundle\Repository\ServiceEntityRepository;
use Doctrine\Persistence\ManagerRegistry;

/**
 * @extends ServiceEntityRepository<Device>
 */
class DeviceRepository extends ServiceEntityRepository
{
    public function __construct(ManagerRegistry $registry)
    {
        parent::__construct($registry, Device::class);
    }

    /**
     * Retourne tous les appareils appartenant à un utilisateur avec leurs capteurs préchargés.
     *
     * @return Device[]
     */
    public function findByUserWithSensors(User $user): array
    {
        return $this->createQueryBuilder('d')
            ->leftJoin('d.sensors', 's')
            ->addSelect('s')
            ->andWhere('d.user = :user')
            ->setParameter('user', $user)
            ->orderBy('d.id', 'ASC')
            ->getQuery()
            ->getResult();
    }
}
