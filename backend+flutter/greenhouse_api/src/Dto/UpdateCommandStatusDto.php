<?php

namespace App\Dto;

use Symfony\Component\Validator\Constraints as Assert;

final class UpdateCommandStatusDto
{
    public const ALLOWED_STATUSES = ['executed', 'failed', 'expired'];

    #[Assert\NotBlank(message: 'Le statut est obligatoire.')]
    #[Assert\Choice(
        choices: self::ALLOWED_STATUSES,
        message: 'Le statut doit être executed, failed ou expired.'
    )]
    public string $status = '';

    public ?string $executedAt = null;
}
