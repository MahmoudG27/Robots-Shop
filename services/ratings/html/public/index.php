<?php

declare(strict_types=1);

require dirname(__DIR__).'/vendor/autoload.php';

use MG\RobotShop\Ratings\Kernel;
use Symfony\Component\HttpFoundation\Request;

$env = getenv('APP_ENV') ?: 'prod';

// Debug mode exposes stack traces and internals; only enable it outside prod
// or when explicitly requested with APP_DEBUG=1.
$debugEnv = getenv('APP_DEBUG');
$debug = $debugEnv !== false ? filter_var($debugEnv, FILTER_VALIDATE_BOOLEAN) : $env !== 'prod';

$kernel = new Kernel($env, $debug);
$request = Request::createFromGlobals();
$response = $kernel->handle($request);
$response->send();
$kernel->terminate($request, $response);
