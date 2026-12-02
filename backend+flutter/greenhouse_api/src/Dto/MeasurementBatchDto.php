<?php

namespace App\Dto;

use Symfony\Component\Validator\Constraints as Assert;

final class MeasurementBatchDto
{
    #[Assert\NotNull(message: 'deviceId est obligatoire.')]
    #[Assert\Positive(message: 'deviceId doit etre un entier positif.')]
    public ?int $deviceId = null;

    /**
     * @var ReadingDto[]
     */
    #[Assert\NotNull(message: 'readings est obligatoire.')]
    #[Assert\Count(
        min: 1,
        max: 20,
        minMessage: 'Au moins une mesure est requise.',
        maxMessage: 'Maximum {{ limit }} mesures par lot.'
    )]
    #[Assert\Valid]
    public array $readings = [];
}
