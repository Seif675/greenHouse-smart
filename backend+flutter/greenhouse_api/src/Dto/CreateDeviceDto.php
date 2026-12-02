<?php

namespace App\Dto;

use Symfony\Component\Validator\Constraints as Assert;

final class CreateDeviceDto
{
    #[Assert\NotBlank(message: 'Le nom de l\'appareil est obligatoire.')]
    #[Assert\Length(max: 100)]
    public string $name = '';

    #[Assert\Length(max: 150)]
    public ?string $location = null;

    public ?bool $isActive = true;
}
