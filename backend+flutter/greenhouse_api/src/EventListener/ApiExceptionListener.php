<?php

namespace App\EventListener;

use App\Exception\ApiException;
use Symfony\Component\EventDispatcher\Attribute\AsEventListener;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpKernel\Event\ExceptionEvent;
use Symfony\Component\HttpKernel\Exception\HttpExceptionInterface;
use Symfony\Component\HttpKernel\KernelEvents;
use Symfony\Component\Validator\Exception\ValidationFailedException;

#[AsEventListener(event: KernelEvents::EXCEPTION, priority: 10)]
final class ApiExceptionListener
{
    public function __invoke(ExceptionEvent $event): void
    {
        $request = $event->getRequest();
        $exception = $event->getThrowable();

        if ($exception instanceof ApiException) {
            $payload = [
                'error' => [
                    'code' => $exception->getErrorCode(),
                    'message' => $exception->getMessage(),
                ],
            ];

            if ($exception->getDetails() !== []) {
                $payload['error']['details'] = $exception->getDetails();
            }

            $event->setResponse(new JsonResponse($payload, $exception->getStatusCode()));

            return;
        }

        // Format uniforme pour nos contrôleurs API IoT personnalisés
        $controller = (string) $request->attributes->get('_controller', '');
        if (
            ($request->getPathInfo() !== '/api/measurements' && !str_starts_with($controller, 'App\\Controller\\Api\\'))
            || !$exception instanceof HttpExceptionInterface
        ) {
            return;
        }

        $previous = $exception->getPrevious();
        if ($previous instanceof ValidationFailedException) {
            $details = [];
            foreach ($previous->getViolations() as $violation) {
                $details[] = [
                    'field' => $violation->getPropertyPath(),
                    'message' => $violation->getMessage(),
                ];
            }

            $event->setResponse(new JsonResponse([
                'error' => [
                    'code' => 'VALIDATION_ERROR',
                    'message' => 'Donnees de mesure invalides.',
                    'details' => $details,
                ],
            ], 422));

            return;
        }

        $event->setResponse(new JsonResponse([
            'error' => [
                'code' => 'BAD_REQUEST',
                'message' => $exception->getMessage() ?: 'Requete JSON invalide.',
            ],
        ], $exception->getStatusCode()));
    }
}
