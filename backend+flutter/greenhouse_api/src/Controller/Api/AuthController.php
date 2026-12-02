<?php

namespace App\Controller\Api;

use App\Exception\ApiException;
use App\Service\GreenhouseApiHelper;
use App\Service\RefreshTokenManager;
use Lexik\Bundle\JWTAuthenticationBundle\Services\JWTTokenManagerInterface;
use Symfony\Bundle\FrameworkBundle\Controller\AbstractController;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\Routing\Attribute\Route;

final class AuthController extends AbstractController
{
    /**
     * POST /api/token/refresh {"refreshToken": "..."} : nouveau JWT et nouveau refreshToken.
     * Le jeton fourni est consommé (usage unique).
     */
    #[Route('/api/token/refresh', name: 'api_token_refresh', methods: ['POST'])]
    public function refresh(
        Request $request,
        RefreshTokenManager $refreshTokenManager,
        JWTTokenManagerInterface $jwtManager,
    ): JsonResponse {
        $payload = json_decode($request->getContent() ?: '{}', true);
        $plain = is_array($payload) ? (string) ($payload['refreshToken'] ?? $payload['refresh_token'] ?? '') : '';

        $user = $refreshTokenManager->consume($plain);
        if ($user === null) {
            throw new ApiException(Response::HTTP_UNAUTHORIZED, 'INVALID_REFRESH_TOKEN', 'Jeton de rafraîchissement invalide ou expiré.');
        }

        return $this->json([
            'token' => $jwtManager->create($user),
            'refreshToken' => $refreshTokenManager->create($user),
        ]);
    }

    /** GET /api/me : profil de l'utilisateur connecté. */
    #[Route('/api/me', name: 'api_me', methods: ['GET'])]
    public function me(GreenhouseApiHelper $helper): JsonResponse
    {
        $user = $helper->requireAuthenticatedUser($this->getUser());

        return $this->json([
            'id' => $user->getId(),
            'firstName' => $user->getFirstName(),
            'lastName' => $user->getLastName(),
            'email' => $user->getEmail(),
            'devicesCount' => $user->getDevices()->count(),
        ]);
    }
}
