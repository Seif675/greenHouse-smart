<?php

namespace App\Dto;

use Symfony\Component\Validator\Constraints as Assert;
use Symfony\Component\Validator\Context\ExecutionContextInterface;

#[Assert\Callback('validatePhysicalBounds')]
final class ReadingDto
{
    public const ALLOWED_SENSORS = [
        'temperature' => ['min' => -10.0, 'max' => 60.0, 'unit' => '°C'],
        'air_humidity' => ['min' => 0.0, 'max' => 100.0, 'unit' => '%'],
        'light' => ['min' => 0.0, 'max' => 100000.0, 'unit' => 'lux'],
        'soil_moisture' => ['min' => 0.0, 'max' => 100.0, 'unit' => '%'],
    ];

    #[Assert\NotBlank(message: 'Le type de capteur est obligatoire.')]
    #[Assert\Choice(
        choices: ['temperature', 'air_humidity', 'light', 'soil_moisture'],
        message: 'Type de capteur inconnu ({{ value }}).'
    )]
    public string $sensor = '';

    #[Assert\NotNull(message: 'La valeur est obligatoire.')]
    #[Assert\Type(type: ['int', 'float'], message: 'La valeur doit etre un nombre.')]
    public int|float|null $value = null;

    public ?string $measuredAt = null;

    public function validatePhysicalBounds(ExecutionContextInterface $context): void
    {
        if (!isset(self::ALLOWED_SENSORS[$this->sensor]) || $this->value === null) {
            return;
        }

        $val = (float) $this->value;
        if (!is_finite($val)) {
            $context->buildViolation('La valeur doit etre finie.')
                ->atPath('value')
                ->addViolation();
            return;
        }

        $bounds = self::ALLOWED_SENSORS[$this->sensor];
        if ($val < $bounds['min'] || $val > $bounds['max']) {
            $context->buildViolation(sprintf(
                'Valeur hors limites pour "%s" (%s..%s %s).',
                $this->sensor,
                $bounds['min'],
                $bounds['max'],
                $bounds['unit']
            ))
                ->atPath('value')
                ->addViolation();
        }
    }
}
