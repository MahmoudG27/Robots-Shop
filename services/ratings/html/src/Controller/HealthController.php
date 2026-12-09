<?php

declare(strict_types=1);

namespace MG\RobotShop\Ratings\Controller;

use MG\RobotShop\Ratings\Service\HealthCheckService;
use Psr\Log\LoggerAwareInterface;
use Psr\Log\LoggerAwareTrait;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\Routing\Annotation\Route;

class HealthController implements LoggerAwareInterface
{
    use LoggerAwareTrait;

    /**
     * @var HealthCheckService
     */
    private $healthCheckService;

    public function __construct(HealthCheckService $healthCheckService)
    {
        $this->healthCheckService = $healthCheckService;
    }

    /**
     * Liveness: the PHP process answers. Must not depend on MySQL, or a DB
     * outage would make Kubernetes restart every ratings pod.
     *
     * @Route("/_live", methods={"GET"})
     */
    public function live(): Response
    {
        return new JsonResponse(['live' => true]);
    }

    /**
     * Readiness: can we serve traffic (DB reachable)?
     *
     * @Route("/_health", methods={"GET"})
     */
    public function health(): Response
    {
        $checks = [
            'pdo_connectivity' => $this->healthCheckService->checkConnectivity(),
        ];

        if ($this->logger) {
            $this->logger->info('Health-Check', $checks);
        }

        return new JsonResponse(
            $checks,
            $checks['pdo_connectivity'] ? Response::HTTP_OK : Response::HTTP_SERVICE_UNAVAILABLE
        );
    }
}
