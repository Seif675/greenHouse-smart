<?php

namespace App\Entity;

use App\Repository\CommandRepository;
use Doctrine\DBAL\Types\Types;
use Doctrine\ORM\Mapping as ORM;
use Symfony\Component\Serializer\Attribute\Groups;
use Symfony\Component\Serializer\Attribute\SerializedName;

#[ORM\Entity(repositoryClass: CommandRepository::class)]
#[ORM\Table(name: 'commands')]
#[ORM\Index(name: 'idx_commands_pending', columns: ['device_id'], options: ['where' => "((status)::text = 'pending'::text)"])]
class Command
{
    #[ORM\Id]
    #[ORM\GeneratedValue]
    #[ORM\Column]
    #[Groups(['command:read'])]
    private ?int $id = null;

    #[ORM\ManyToOne(inversedBy: 'commands')]
    #[ORM\JoinColumn(name: 'device_id', nullable: false, onDelete: 'CASCADE')]
    private ?Device $device = null;

    #[ORM\ManyToOne(inversedBy: 'createdCommands')]
    #[ORM\JoinColumn(name: 'created_by', nullable: true, onDelete: 'SET NULL')]
    private ?User $createdBy = null;

    #[ORM\Column(length: 30)]
    #[Groups(['command:read'])]
    private string $actuator = '';

    #[ORM\Column(length: 10)]
    #[Groups(['command:read'])]
    private string $action = 'off';

    #[ORM\Column(nullable: true)]
    #[Groups(['command:read'])]
    private ?int $durationSeconds = null;

    /** Intensité / ouverture en % (ventilateur, ouvrants, lampe), facultative. */
    #[ORM\Column(nullable: true)]
    #[Groups(['command:read'])]
    private ?int $value = null;

    #[ORM\Column(length: 15)]
    #[Groups(['command:read'])]
    private string $status = 'pending';

    #[ORM\Column(type: Types::DATETIMETZ_IMMUTABLE)]
    #[Groups(['command:read'])]
    private \DateTimeImmutable $createdAt;

    #[ORM\Column(type: Types::DATETIMETZ_IMMUTABLE, nullable: true)]
    #[Groups(['command:read'])]
    private ?\DateTimeImmutable $executedAt = null;

    public function __construct()
    {
        $this->createdAt = new \DateTimeImmutable();
    }

    public function getId(): ?int
    {
        return $this->id;
    }

    public function getDevice(): ?Device
    {
        return $this->device;
    }

    public function setDevice(?Device $device): static
    {
        $this->device = $device;

        return $this;
    }

    public function getCreatedBy(): ?User
    {
        return $this->createdBy;
    }

    public function setCreatedBy(?User $createdBy): static
    {
        $this->createdBy = $createdBy;

        return $this;
    }

    public function getActuator(): string
    {
        return $this->actuator;
    }

    public function setActuator(string $actuator): static
    {
        $this->actuator = $actuator;

        return $this;
    }

    public function getAction(): string
    {
        return $this->action;
    }

    public function setAction(string $action): static
    {
        $this->action = $action;

        return $this;
    }

    public function getDurationSeconds(): ?int
    {
        return $this->durationSeconds;
    }

    public function setDurationSeconds(?int $durationSeconds): static
    {
        $this->durationSeconds = $durationSeconds;

        return $this;
    }

    public function getValue(): ?int
    {
        return $this->value;
    }

    public function setValue(?int $value): static
    {
        $this->value = $value;

        return $this;
    }

    public function getStatus(): string
    {
        return $this->status;
    }

    public function setStatus(string $status): static
    {
        $this->status = $status;

        return $this;
    }

    public function getCreatedAt(): \DateTimeImmutable
    {
        return $this->createdAt;
    }

    public function setCreatedAt(\DateTimeImmutable $createdAt): static
    {
        $this->createdAt = $createdAt;

        return $this;
    }

    public function getExecutedAt(): ?\DateTimeImmutable
    {
        return $this->executedAt;
    }

    public function setExecutedAt(?\DateTimeImmutable $executedAt): static
    {
        $this->executedAt = $executedAt;

        return $this;
    }

    #[Groups(['command:read'])]
    #[SerializedName('deviceId')]
    public function getDeviceId(): ?int
    {
        return $this->device?->getId();
    }
}
