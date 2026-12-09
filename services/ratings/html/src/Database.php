<?php

declare(strict_types=1);

namespace MG\RobotShop\Ratings;

use PDO;
use PDOException;
use Psr\Log\LoggerAwareInterface;
use Psr\Log\LoggerAwareTrait;

class Database implements LoggerAwareInterface
{
    use LoggerAwareTrait;

    /**
     * @var string
     */
    private $dsn;

    /**
     * @var string
     */
    private $user;

    /**
     * @var string
     */
    private $password;

    public function __construct(string $dsn, string $user, string $password)
    {
        $this->dsn = $dsn;
        $this->user = $user;
        $this->password = $password;
    }

    /**
     * @throws PDOException when the database is unreachable
     */
    public function getConnection(): PDO
    {
        $opt = [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES => false,
            PDO::ATTR_TIMEOUT => 3,
        ];

        try {
            return new PDO($this->dsn, $this->user, $this->password, $opt);
        } catch (PDOException $e) {
            // log and rethrow: returning null here would violate the PDO
            // return type and surface as an opaque TypeError
            if ($this->logger) {
                $this->logger->error('Database error '.$e->getMessage());
            }

            throw $e;
        }
    }
}
