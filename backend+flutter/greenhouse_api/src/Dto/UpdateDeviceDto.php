<?php

namespace App\Dto;

use Symfony\Component\Validator\Constraints as Assert;

final class UpdateDeviceDto
{
    #[Assert\Length(min: 1, max: 100)]
    public ?string $name = null;

    #[Assert\Length(max: 150)]
    public ?string $location = null;

    public ?bool $isActive = null;
}
