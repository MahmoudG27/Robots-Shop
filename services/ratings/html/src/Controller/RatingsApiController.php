<?php

declare(strict_types=1);

namespace MG\RobotShop\Ratings\Controller;

use MG\RobotShop\Ratings\Service\CatalogueService;
use MG\RobotShop\Ratings\Service\RatingsService;
use MG\RobotShop\Ratings\Metrics\MetricsRegistry;
use Psr\Log\LoggerAwareInterface;
use Psr\Log\LoggerAwareTrait;
use Symfony\Component\HttpFoundation\JsonResponse;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\HttpFoundation\Response;
use Symfony\Component\HttpKernel\Exception\HttpException;
use Symfony\Component\HttpKernel\Exception\NotFoundHttpException;
use Symfony\Component\Routing\Annotation\Route;

/**
 * @Route("/api")
 */
class RatingsApiController implements LoggerAwareInterface
{
    use LoggerAwareTrait;

    /**
     * @var RatingsService
     */
    private $ratingsService;

    /**
     * @var CatalogueService
     */
    private $catalogueService;

    public function __construct(CatalogueService $catalogueService, RatingsService $ratingsService)
    {
        $this->ratingsService = $ratingsService;
        $this->catalogueService = $catalogueService;
    }

    /**
     * @Route(path="/rate/{sku}/{score}", methods={"PUT"})
     */
    public function put(Request $request, string $sku, int $score): Response
    {
        $score = min(max(1, $score), 5);

        try {
            $exists = $this->catalogueService->checkSKU($sku);
        } catch (\Exception $e) {
            $this->countRequest('PUT', '/api/rate', 500);
            throw new HttpException(500, $e->getMessage(), $e);
        }

        if (false === $exists) {
            $this->countRequest('PUT', '/api/rate', 404);
            throw new NotFoundHttpException("$sku not found");
        }

        try {
            $this->ratingsService->addRating($sku, $score);
        } catch (\Exception $e) {
            $this->countRequest('PUT', '/api/rate', 500);
            throw new HttpException(500, 'Unable to update rating', $e);
        }

        $this->countRequest('PUT', '/api/rate', 200);

        return new JsonResponse([
            'success' => true,
        ]);
    }

    /**
     * @Route("/fetch/{sku}", methods={"GET"})
     */
    public function get(Request $request, string $sku): Response
    {
        try {
            $data = $this->ratingsService->ratingBySku($sku);
        } catch (\Exception $e) {
            $this->countRequest('GET', '/api/fetch', 500);
            throw new HttpException(500, $e->getMessage(), $e);
        }

        if ($data['rating_count'] === 0) {
            $this->countRequest('GET', '/api/fetch', 404);
            throw new NotFoundHttpException("$sku not found");
        }

        $this->countRequest('GET', '/api/fetch', 200);

        return new JsonResponse($data);
    }

    /**
     * Metrics live in Redis; a Redis outage must not fail the API request.
     */
    private function countRequest(string $method, string $route, int $status): void
    {
        try {
            MetricsRegistry::getRegistry()
                ->getOrRegisterCounter(
                    'ratings',
                    'http_requests_total',
                    'Total HTTP Requests',
                    ['method', 'route', 'status']
                )
                ->inc([$method, $route, (string) $status]);
        } catch (\Throwable $e) {
            if ($this->logger) {
                $this->logger->warning('failed to record metric: '.$e->getMessage());
            }
        }
    }
}
