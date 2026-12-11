<?php

namespace App\Dto;

use Symfony\Component\Validator\Constraints as Assert;

final class CreateCommandDto
{
    public const ALLOWED_ACTUATORS = [
        'pump',
        'valve',
        'fan',
        'roof',
        'motor',
        'led',
        'grow_lamp',
        'camera',     // ESP32-CAM : prendre une photo pour le diagnostic IA
    ];

    public const ALLOWED_ACTIONS = ['on', 'off'];

    #[Assert\NotBlank(message: 'L\'actionneur est obligatoire.')]
    #[Assert\Choice(
        choices: self::ALLOWED_ACTUATORS,
        message: 'Actionneur non supporté.'
    )]
    public string $actuator = '';

    #[Assert\NotBlank(message: 'L\'action est obligatoire.')]
    #[Assert\Choice(
        choices: self::ALLOWED_ACTIONS,
        message: 'L\'action doit être "on" ou "off".'
    )]
    public string $action = '';

    #[Assert\Positive(message: 'durationSeconds doit être strictement positif.')]
    #[Assert\LessThanOrEqual(value: 86400, message: 'durationSeconds ne doit pas dépasser 86400 secondes.')]
    public ?int $durationSeconds = null;

    /** Intensité / ouverture 0..100 % (ventilateur, ouvrants, lampe). */
    #[Assert\Range(min: 0, max: 100, notInRangeMessage: 'value doit être compris entre 0 et 100.')]
    public ?int $value = null;
}
