<?php

declare(strict_types=1);

namespace MG\RobotShop\Ratings\Service;

use Exception;
use Psr\Log\LoggerAwareInterface;
use Psr\Log\LoggerAwareTrait;

class CatalogueService implements LoggerAwareInterface
{
    use LoggerAwareTrait;

    /**
     * @var string
     */
    private $catalogueUrl;

    public function __construct(string $catalogueUrl)
    {
        $this->catalogueUrl = $catalogueUrl;
    }

    public function checkSKU(string $sku): bool
    {
        $url = sprintf('%s/product/%s', $this->catalogueUrl, rawurlencode($sku));

        $curl = curl_init($url);
        curl_setopt_array($curl, [
            CURLOPT_RETURNTRANSFER => true,
            // never hang a PHP worker on a slow catalogue
            CURLOPT_CONNECTTIMEOUT => 2,
            CURLOPT_TIMEOUT => 5,
        ]);

        try {
            $data = curl_exec($curl);
            if ($data === false) {
                $this->logger->error('failed to connect to catalogue: '.curl_error($curl));
                throw new Exception('Failed to connect to catalogue');
            }

            $status = curl_getinfo($curl, CURLINFO_RESPONSE_CODE);
            $this->logger->info("catalogue status $status");

            if ($status >= 500) {
                throw new Exception("Catalogue error $status");
            }

            return 200 === $status;
        } finally {
            curl_close($curl);
        }
    }
}
