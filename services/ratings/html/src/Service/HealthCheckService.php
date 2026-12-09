<?php

declare(strict_types=1);

namespace MG\RobotShop\Ratings\Service;

use MG\RobotShop\Ratings\Database;
use Psr\Log\LoggerAwareInterface;
use Psr\Log\LoggerAwareTrait;

class HealthCheckService implements LoggerAwareInterface
{
    use LoggerAwareTrait;

    /**
     * @var Database
     */
    private $database;

    // Takes the Database factory, not a PDO: injecting PDO would open the
    // connection while building the controller, so a DB outage would crash
    // before the health check could report it.
    public function __construct(Database $database)
    {
        $this->database = $database;
    }

    public function checkConnectivity(): bool
    {
        try {
            $stmt = $this->database->getConnection()->query('SELECT 1');

            return $stmt !== false;
        } catch (\Throwable $e) {
            if ($this->logger) {
                $this->logger->error('DB health check failed: '.$e->getMessage());
            }

            return false;
        }
    }
}
