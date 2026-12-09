FROM php:8.3-apache

# System deps + PHP extensions
RUN apt-get update && apt-get install -y --no-install-recommends \
    unzip \
    libzip-dev \
    libssl-dev \
    && pecl install redis \
    && docker-php-ext-enable redis \
    && docker-php-ext-install pdo_mysql opcache zip \
    && rm -rf /var/lib/apt/lists/*

# PHP production settings
RUN echo "opcache.enable=1" >> /usr/local/etc/php/conf.d/opcache.ini \
 && echo "opcache.memory_consumption=128" >> /usr/local/etc/php/conf.d/opcache.ini \
 && echo "opcache.max_accelerated_files=10000" >> /usr/local/etc/php/conf.d/opcache.ini \
 && echo "opcache.validate_timestamps=0" >> /usr/local/etc/php/conf.d/opcache.ini

# Apache modules + mod_status config (server-status, local access only)
RUN a2enmod rewrite status headers
COPY status.conf /etc/apache2/conf-available/robotshop-status.conf
RUN a2enconf robotshop-status

ENV APP_ENV=prod

# Serve only public/ so vendor/, src/ and var/ are not reachable over HTTP
ENV APACHE_DOCUMENT_ROOT=/var/www/html/public
RUN sed -ri -e 's!/var/www/html!${APACHE_DOCUMENT_ROOT}!g' /etc/apache2/sites-available/*.conf \
 && sed -ri -e 's!/var/www/!${APACHE_DOCUMENT_ROOT}!g' /etc/apache2/apache2.conf /etc/apache2/conf-available/*.conf

WORKDIR /var/www/html

COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

# Dependencies first so this layer is cached when only app code changes.
# composer.lock pins exact versions -> reproducible builds; regenerate it with
# `composer update` (platform php is pinned to 8.3 in composer.json).
COPY html/composer.json html/composer.lock ./
RUN composer install --no-dev --no-scripts --no-autoloader --no-interaction

# App code
COPY html/ ./
RUN composer dump-autoload --no-dev --optimize

# Code stays root-owned (read-only for Apache); only Symfony's var/ is writable
RUN rm -rf var/cache/* var/log/* \
 && mkdir -p var/cache var/log \
 && chown -R www-data:www-data var

EXPOSE 80
