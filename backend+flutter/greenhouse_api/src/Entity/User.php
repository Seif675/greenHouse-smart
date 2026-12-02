<?php

namespace App\Entity;

use ApiPlatform\Metadata\ApiResource;
use ApiPlatform\Metadata\Get;
use ApiPlatform\Metadata\Post;
use App\Repository\UserRepository;
use Doctrine\Common\Collections\ArrayCollection;
use Doctrine\Common\Collections\Collection;
use Doctrine\ORM\Mapping as ORM;
use Symfony\Bridge\Doctrine\Validator\Constraints\UniqueEntity;
use Symfony\Component\Security\Core\User\PasswordAuthenticatedUserInterface;
use Symfony\Component\Security\Core\User\UserInterface;
use Symfony\Component\Serializer\Attribute\Groups;
use Symfony\Component\Validator\Constraints as Assert;

/**
 * Utilisateur de l'application mobile.
 *
 * Exposé par API Platform uniquement pour :
 *  - l'inscription (POST /api/users, public) ;
 *  - la lecture de son propre profil (GET /api/users/{id}).
 * Le hash du mot de passe n'est jamais sérialisé.
 */
#[ApiResource(
    operations: [
        new Get(security: 'object == user', securityMessage: 'Accès refusé à ce profil.'),
        new Post(validationContext: ['groups' => ['Default', 'user:create']]),
    ],
    normalizationContext: ['groups' => ['user:read']],
    denormalizationContext: ['groups' => ['user:write']],
)]
#[ORM\Entity(repositoryClass: UserRepository::class)]
#[ORM\Table(name: '`user`')]
#[ORM\UniqueConstraint(name: 'uq_user_email', columns: ['email'])]
#[UniqueEntity(fields: ['email'], message: 'Un compte existe déjà avec cet e-mail.')]
class User implements UserInterface, PasswordAuthenticatedUserInterface
{
    #[ORM\Id]
    #[ORM\GeneratedValue]
    #[ORM\Column]
    #[Groups(['user:read'])]
    private ?int $id = null;

    #[ORM\Column(length: 255, nullable: true)]
    #[Groups(['user:read', 'user:write'])]
    #[Assert\Length(max: 255)]
    private ?string $firstName = null;

    #[ORM\Column(length: 255, nullable: true)]
    #[Groups(['user:read', 'user:write'])]
    #[Assert\Length(max: 255)]
    private ?string $lastName = null;

    #[ORM\Column(length: 255)]
    #[Groups(['user:read', 'user:write'])]
    #[Assert\NotBlank(message: "L'e-mail est obligatoire.")]
    #[Assert\Email(message: 'Adresse e-mail invalide.')]
    private ?string $email = null;

    /** Hash du mot de passe (jamais exposé). */
    #[ORM\Column(length: 255)]
    private ?string $password = null;

    /** Mot de passe en clair reçu à l'inscription, hashé par UserListener puis effacé. */
    #[Groups(['user:write'])]
    #[Assert\NotBlank(message: 'Le mot de passe est obligatoire.', groups: ['user:create'])]
    #[Assert\Length(min: 6, minMessage: 'Le mot de passe doit contenir au moins {{ limit }} caractères.', groups: ['user:create'])]
    private ?string $plainPassword = null;

    /** Hash SHA-256 du code de réinitialisation à 4 chiffres (mot de passe oublié). */
    #[ORM\Column(length: 64, nullable: true)]
    private ?string $resetCodeHash = null;

    #[ORM\Column(type: 'datetimetz_immutable', nullable: true)]
    private ?\DateTimeImmutable $resetCodeExpiresAt = null;

    #[ORM\Column(options: ['default' => 0])]
    private int $resetAttempts = 0;

    /**
     * @var Collection<int, Device>
     */
    #[ORM\OneToMany(targetEntity: Device::class, mappedBy: 'user')]
    private Collection $devices;

    /**
     * @var Collection<int, Command>
     */
    #[ORM\OneToMany(targetEntity: Command::class, mappedBy: 'createdBy')]
    private Collection $createdCommands;

    public function __construct()
    {
        $this->devices = new ArrayCollection();
        $this->createdCommands = new ArrayCollection();
    }

    public function getId(): ?int
    {
        return $this->id;
    }

    public function getFirstName(): ?string
    {
        return $this->firstName;
    }

    public function setFirstName(?string $firstName): static
    {
        $this->firstName = $firstName !== null ? trim($firstName) : null;

        return $this;
    }

    public function getLastName(): ?string
    {
        return $this->lastName;
    }

    public function setLastName(?string $lastName): static
    {
        $this->lastName = $lastName !== null ? trim($lastName) : null;

        return $this;
    }

    public function getEmail(): ?string
    {
        return $this->email;
    }

    public function setEmail(string $email): static
    {
        $this->email = mb_strtolower(trim($email));

        return $this;
    }

    public function getUserIdentifier(): string
    {
        return (string) $this->email;
    }

    /**
     * @see UserInterface
     */
    public function getRoles(): array
    {
        return ['ROLE_USER'];
    }

    public function eraseCredentials(): void
    {
        $this->plainPassword = null;
    }

    public function getPassword(): ?string
    {
        return $this->password;
    }

    public function setPassword(string $password): static
    {
        $this->password = $password;

        return $this;
    }

    public function getPlainPassword(): ?string
    {
        return $this->plainPassword;
    }

    public function setPlainPassword(?string $plainPassword): static
    {
        $this->plainPassword = $plainPassword;

        return $this;
    }

    public function getResetCodeHash(): ?string
    {
        return $this->resetCodeHash;
    }

    public function getResetCodeExpiresAt(): ?\DateTimeImmutable
    {
        return $this->resetCodeExpiresAt;
    }

    public function getResetAttempts(): int
    {
        return $this->resetAttempts;
    }

    public function startPasswordReset(string $codeHash, \DateTimeImmutable $expiresAt): static
    {
        $this->resetCodeHash = $codeHash;
        $this->resetCodeExpiresAt = $expiresAt;
        $this->resetAttempts = 0;

        return $this;
    }

    public function incrementResetAttempts(): static
    {
        ++$this->resetAttempts;

        return $this;
    }

    public function clearPasswordReset(): static
    {
        $this->resetCodeHash = null;
        $this->resetCodeExpiresAt = null;
        $this->resetAttempts = 0;

        return $this;
    }

    /**
     * @return Collection<int, Command>
     */
    public function getCreatedCommands(): Collection
    {
        return $this->createdCommands;
    }

    public function addCreatedCommand(Command $createdCommand): static
    {
        if (!$this->createdCommands->contains($createdCommand)) {
            $this->createdCommands->add($createdCommand);
            $createdCommand->setCreatedBy($this);
        }

        return $this;
    }

    public function removeCreatedCommand(Command $createdCommand): static
    {
        if ($this->createdCommands->removeElement($createdCommand)) {
            if ($createdCommand->getCreatedBy() === $this) {
                $createdCommand->setCreatedBy(null);
            }
        }

        return $this;
    }

    /**
     * @return Collection<int, Device>
     */
    public function getDevices(): Collection
    {
        return $this->devices;
    }

    public function addDevice(Device $device): static
    {
        if (!$this->devices->contains($device)) {
            $this->devices->add($device);
            $device->setUser($this);
        }

        return $this;
    }

    public function removeDevice(Device $device): static
    {
        if ($this->devices->removeElement($device)) {
            if ($device->getUser() === $this) {
                $device->setUser(null);
            }
        }

        return $this;
    }
}
