<?php

declare(strict_types=1);

namespace MG\RobotShop\Ratings\Service;

use PDO;
use Psr\Log\LoggerAwareInterface;
use Psr\Log\LoggerAwareTrait;

class RatingsService implements LoggerAwareInterface
{
    private const QUERY_RATINGS_BY_SKU = 'select avg_rating, rating_count from ratings where sku = ?';

    // Single atomic statement (sku is the PRIMARY KEY). The previous
    // read-then-write lost votes under concurrent requests. MySQL applies
    // SET assignments left to right, so avg_rating is computed with the old
    // rating_count before rating_count is incremented.
    private const QUERY_ADD_RATING = 'insert into ratings(sku, avg_rating, rating_count) values(?, ?, 1) '
        .'on duplicate key update '
        .'avg_rating = ((avg_rating * rating_count) + ?) / (rating_count + 1), '
        .'rating_count = rating_count + 1';

    use LoggerAwareTrait;

    /**
     * @var PDO
     */
    private $connection;

    public function __construct(PDO $connection)
    {
        $this->connection = $connection;
    }

    public function ratingBySku(string $sku): array
    {
        $stmt = $this->connection->prepare(self::QUERY_RATINGS_BY_SKU);
        if (false === $stmt->execute([$sku])) {
            $this->logger->error('failed to query data');

            throw new \Exception('Failed to query data', 500);
        }

        $data = $stmt->fetch();
        if ($data) {
            // DECIMAL columns come back as strings
            $data['avg_rating'] = (float) $data['avg_rating'];
            $data['rating_count'] = (int) $data['rating_count'];

            return $data;
        }

        // nicer to return an empty record than throw 404
        return ['avg_rating' => 0, 'rating_count' => 0];
    }

    public function addRating(string $sku, int $score): void
    {
        $stmt = $this->connection->prepare(self::QUERY_ADD_RATING);
        if (!$stmt->execute([$sku, $score, $score])) {
            $this->logger->error('failed to add rating');
            throw new \Exception('Failed to add rating', 500);
        }
    }
}
