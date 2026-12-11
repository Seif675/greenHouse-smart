<?php

namespace App\Entity;

use App\Repository\PlantDiagnosisRepository;
use Doctrine\DBAL\Types\Types;
use Doctrine\ORM\Mapping as ORM;
use Symfony\Component\Serializer\Attribute\Groups;
use Symfony\Component\Serializer\Attribute\Ignore;
use Symfony\Component\Serializer\Attribute\SerializedName;

/**
 * Photo d'une feuille (ESP32-CAM ou téléphone) et diagnostic du modèle IA.
 * L'image est gardée en base (bytea) car le disque du serveur Render n'est pas persistant.
 */
#[ORM\Entity(repositoryClass: PlantDiagnosisRepository::class)]
#[ORM\Table(name: 'plant_diagnoses')]
#[ORM\Index(name: 'idx_plant_diagnoses_device_created', columns: ['device_id', 'created_at'])]
class PlantDiagnosis
{
    public const SOURCES = ['esp32cam', 'app'];

    #[ORM\Id]
    #[ORM\GeneratedValue]
    #[ORM\Column]
    #[Groups(['diagnosis:read'])]
    private ?int $id = null;

    #[ORM\ManyToOne]
    #[ORM\JoinColumn(name: 'device_id', nullable: false, onDelete: 'CASCADE')]
    #[Ignore]
    private ?Device $device = null;

    /** @var resource|string|null */
    #[ORM\Column(type: Types::BLOB)]
    #[Ignore]
    private mixed $image = null;

    #[ORM\Column(length: 30)]
    #[Groups(['diagnosis:read'])]
    private string $mimeType = 'image/jpeg';

    #[ORM\Column(length: 10)]
    #[Groups(['diagnosis:read'])]
    private string $source = 'esp32cam';

    #[ORM\Column(length: 40)]
    #[Groups(['diagnosis:read'])]
    private string $plant = '';

    #[ORM\Column(length: 80, nullable: true)]
    #[Groups(['diagnosis:read'])]
    private ?string $disease = null;

    #[ORM\Column]
    #[Groups(['diagnosis:read'])]
    private bool $healthy = true;

    #[ORM\Column(length: 80)]
    #[Groups(['diagnosis:read'])]
    private string $label = '';

    #[ORM\Column]
    #[Groups(['diagnosis:read'])]
    private float $confidence = 0.0;

    #[ORM\Column(type: Types::TEXT)]
    #[Groups(['diagnosis:read'])]
    private string $advice = '';

    /** @var list<array<string, mixed>> */
    #[ORM\Column(type: Types::JSON)]
    #[Groups(['diagnosis:read'])]
    private array $top = [];

    #[ORM\Column(type: Types::DATETIMETZ_IMMUTABLE)]
    #[Groups(['diagnosis:read'])]
    private \DateTimeImmutable $createdAt;

    public function __construct()
    {
        $this->createdAt = new \DateTimeImmutable('now', new \DateTimeZone('UTC'));
    }

    public function getId(): ?int { return $this->id; }

    public function getDevice(): ?Device { return $this->device; }

    public function setDevice(Device $device): static { $this->device = $device; return $this; }

    #[Groups(['diagnosis:read'])]
    #[SerializedName('deviceId')]
    public function getDeviceId(): ?int { return $this->device?->getId(); }

    public function getImageBytes(): string
    {
        if (is_resource($this->image)) {
            rewind($this->image);

            return (string) stream_get_contents($this->image);
        }

        return (string) $this->image;
    }

    public function setImageBytes(string $bytes): static { $this->image = $bytes; return $this; }

    public function getMimeType(): string { return $this->mimeType; }

    public function setMimeType(string $mimeType): static { $this->mimeType = $mimeType; return $this; }

    public function getSource(): string { return $this->source; }

    public function setSource(string $source): static { $this->source = $source; return $this; }

    public function getPlant(): string { return $this->plant; }

    public function getDisease(): ?string { return $this->disease; }

    public function isHealthy(): bool { return $this->healthy; }

    public function getLabel(): string { return $this->label; }

    public function getConfidence(): float { return $this->confidence; }

    public function getAdvice(): string { return $this->advice; }

    /** @return list<array<string, mixed>> */
    public function getTop(): array { return $this->top; }

    public function getCreatedAt(): \DateTimeImmutable { return $this->createdAt; }

    /**
     * @param array{plant: string, disease: ?string, healthy: bool, label: string, confidence: float, advice: string, top: list<array<string, mixed>>} $result
     */
    public function applyResult(array $result): static
    {
        $this->plant = $result['plant'];
        $this->disease = $result['disease'];
        $this->healthy = $result['healthy'];
        $this->label = $result['label'];
        $this->confidence = $result['confidence'];
        $this->advice = $result['advice'];
        $this->top = $result['top'];

        return $this;
    }
}
