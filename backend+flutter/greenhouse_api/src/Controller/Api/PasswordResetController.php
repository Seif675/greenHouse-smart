<?php

namespace App\Controller\Api;

use App\Entity\RefreshToken;
use App\Entity\User;
use App\Exception\ApiException;
use App\Repository\UserRepository;
use Doctrine\ORM\EntityManagerInterface;
use Psr\Log\LoggerInterface;
use Symfony\Bundle\FrameworkBundle\Controller\AbstractController;
use Symfony\Component\DependencyInjection\Attribute\Autowire;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\Mailer\MailerInterface;
use Symfony\Component\Mime\Email;
use Symfony\Component\PasswordHasher\Hasher\UserPasswordHasherInterface;
use Symfony\Component\Routing\Attribute\Route;

/**
 * Mot de passe oublié en trois étapes (écrans Flutter « forgot » puis « reset ») :
 *  1. POST /api/forgot-password     {email}                     -> envoie un code à 4 chiffres par e-mail
 *  2. POST /api/verify-reset-code   {email, code}               -> vérifie le code
 *  3. POST /api/reset-password      {email, code, newPassword}  -> change le mot de passe
 *
 * Le code expire au bout de 15 minutes et 5 essais au maximum sont autorisés.
 */
final class PasswordResetController extends AbstractController
{
    private const CODE_TTL_MINUTES = 15;
    private const MAX_ATTEMPTS = 5;

    public function __construct(
        private readonly UserRepository $userRepository,
        private readonly EntityManagerInterface $entityManager,
        private readonly LoggerInterface $logger,
        #[Autowire('%env(default::MAILER_DSN)%')] private readonly ?string $mailerDsn,
        #[Autowire('%env(default:mailer_from_default:MAILER_FROM)%')] private readonly string $mailerFrom,
        #[Autowire('%kernel.environment%')] private readonly string $environment,
    ) {
    }

    #[Route('/api/forgot-password', name: 'api_forgot_password', methods: ['POST'])]
    public function forgot(Request $request, MailerInterface $mailer): JsonResponse
    {
        $email = $this->readEmail($request);
        $user = $this->userRepository->findOneBy(['email' => $email]);

        $response = [
            'status' => 'ok',
            'message' => 'Si un compte existe pour cet e-mail, un code de vérification a été envoyé.',
        ];

        // Réponse identique que le compte existe ou non (pas de fuite d'information).
        if (!$user instanceof User) {
            return $this->json($response);
        }

        $code = str_pad((string) random_int(0, 9999), 4, '0', STR_PAD_LEFT);
        $user->startPasswordReset(
            $this->hashCode($email, $code),
            new \DateTimeImmutable(sprintf('+%d minutes', self::CODE_TTL_MINUTES))
        );
        $this->entityManager->flush();

        $mailConfigured = $this->mailerDsn !== null && $this->mailerDsn !== '' && !str_starts_with($this->mailerDsn, 'null://');
        if ($mailConfigured) {
            try {
                $mailer->send(
                    (new Email())
                        ->from($this->mailerFrom)
                        ->to($email)
                        ->subject('Votre code de réinitialisation Verdia')
                        ->text(sprintf(
                            "Bonjour,\n\nVotre code de réinitialisation est : %s\nIl expire dans %d minutes.\n\nSi vous n'êtes pas à l'origine de cette demande, ignorez ce message.",
                            $code,
                            self::CODE_TTL_MINUTES
                        ))
                );
            } catch (\Throwable $e) {
                $this->logger->error('Envoi du code de réinitialisation impossible : '.$e->getMessage());
                throw new ApiException(Response::HTTP_SERVICE_UNAVAILABLE, 'MAIL_FAILED', 'Impossible d\'envoyer l\'e-mail pour le moment.');
            }
        } else {
            // Aucun serveur d'e-mail configuré : le code est écrit dans les logs du serveur.
            $this->logger->warning(sprintf('MAILER_DSN absent : code de réinitialisation pour %s = %s', $email, $code));
            if ($this->environment === 'dev') {
                $response['devCode'] = $code;
            }
        }

        return $this->json($response);
    }

    #[Route('/api/verify-reset-code', name: 'api_verify_reset_code', methods: ['POST'])]
    public function verify(Request $request): JsonResponse
    {
        $data = $this->readJson($request);
        $this->requireValidCode($this->readEmail($request), (string) ($data['code'] ?? ''));

        return $this->json(['status' => 'ok', 'message' => 'Code valide.']);
    }

    #[Route('/api/reset-password', name: 'api_reset_password', methods: ['POST'])]
    public function reset(Request $request, UserPasswordHasherInterface $hasher): JsonResponse
    {
        $data = $this->readJson($request);
        $newPassword = (string) ($data['newPassword'] ?? $data['password'] ?? '');
        if (mb_strlen($newPassword) < 6) {
            throw new ApiException(Response::HTTP_UNPROCESSABLE_ENTITY, 'WEAK_PASSWORD', 'Le mot de passe doit contenir au moins 6 caractères.');
        }

        $user = $this->requireValidCode($this->readEmail($request), (string) ($data['code'] ?? ''));
        $user->setPassword($hasher->hashPassword($user, $newPassword));
        $user->clearPasswordReset();

        // Un mot de passe compromis ne doit plus permettre de rester connecté (tableau 19.1).
        $this->entityManager->createQueryBuilder()
            ->delete(RefreshToken::class, 'r')
            ->where('r.user = :user')
            ->setParameter('user', $user)
            ->getQuery()
            ->execute();

        $this->entityManager->flush();

        return $this->json(['status' => 'ok', 'message' => 'Mot de passe mis à jour.']);
    }

    private function requireValidCode(string $email, string $code): User
    {
        $user = $this->userRepository->findOneBy(['email' => $email]);
        $invalid = new ApiException(Response::HTTP_BAD_REQUEST, 'INVALID_CODE', 'Code incorrect ou expiré.');

        if (!$user instanceof User || $user->getResetCodeHash() === null) {
            throw $invalid;
        }

        if ($user->getResetCodeExpiresAt() === null || $user->getResetCodeExpiresAt() < new \DateTimeImmutable()
            || $user->getResetAttempts() >= self::MAX_ATTEMPTS) {
            $user->clearPasswordReset();
            $this->entityManager->flush();
            throw $invalid;
        }

        if (!hash_equals($user->getResetCodeHash(), $this->hashCode($email, trim($code)))) {
            $user->incrementResetAttempts();
            $this->entityManager->flush();
            throw $invalid;
        }

        return $user;
    }

    private function hashCode(string $email, string $code): string
    {
        return hash('sha256', $email.'|'.$code);
    }

    /** @return array<string, mixed> */
    private function readJson(Request $request): array
    {
        $data = json_decode($request->getContent() ?: '{}', true);

        return is_array($data) ? $data : [];
    }

    private function readEmail(Request $request): string
    {
        $email = mb_strtolower(trim((string) ($this->readJson($request)['email'] ?? '')));
        if ($email === '' || !filter_var($email, FILTER_VALIDATE_EMAIL)) {
            throw new ApiException(Response::HTTP_UNPROCESSABLE_ENTITY, 'INVALID_EMAIL', 'Adresse e-mail invalide.');
        }

        return $email;
    }
}
