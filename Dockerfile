# =====================================================================
# Smart Greenhouse : image unique pour Render
#   - API Symfony 7.4 (PHP 8.4 + Apache)        -> https://<service>.onrender.com/api
#   - Application Flutter Web (Verdia)           -> https://<service>.onrender.com/app/
# La base PostgreSQL est fournie par Render (variable DATABASE_URL).
# =====================================================================

# Certificat racine supplémentaire, uniquement pour un build local derrière un antivirus
# qui inspecte le HTTPS (ex. Avast). Inutile sur Render : laisser vide.
ARG EXTRA_CA_B64=""

# ---------- 1) API Symfony (PHP + Apache) ----------
FROM php:8.4-apache AS api
ARG EXTRA_CA_B64

RUN if [ -n "$EXTRA_CA_B64" ]; then echo "$EXTRA_CA_B64" | base64 -d > /usr/local/share/ca-certificates/extra.crt && update-ca-certificates; fi

# ffi + gd : diagnostic IA des feuilles (modèle ONNX exécuté par ONNX Runtime via FFI, image lue avec GD)
RUN apt-get update && apt-get install -y --no-install-recommends libpq-dev libicu-dev libzip-dev unzip curl \
        libffi-dev libjpeg62-turbo-dev libpng-dev \
    && docker-php-ext-configure gd --with-jpeg \
    && docker-php-ext-install pdo_pgsql intl zip opcache ffi gd \
    && apt-get clean && rm -rf /var/lib/apt/lists/*

RUN a2enmod rewrite headers \
    && rm -f /etc/apache2/sites-enabled/000-default.conf \
    && echo 'Listen ${PORT}' > /etc/apache2/ports.conf \
    && { echo 'opcache.enable=1'; echo 'opcache.memory_consumption=128'; echo 'opcache.max_accelerated_files=20000'; echo 'opcache.validate_timestamps=0'; echo 'expose_php=Off'; echo 'ffi.enable=1'; echo 'memory_limit=256M'; } > /usr/local/etc/php/conf.d/zz-prod.ini

COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

ENV APP_ENV=prod \
    APP_DEBUG=0 \
    PORT=10000 \
    COMPOSER_ALLOW_SUPERUSER=1

WORKDIR /var/www/html
COPY backend+flutter/greenhouse_api/composer.json backend+flutter/greenhouse_api/composer.lock backend+flutter/greenhouse_api/symfony.lock ./
RUN composer install --no-dev --no-scripts --no-autoloader --prefer-dist --no-interaction \
    && php -d memory_limit=1G -r "require 'vendor/ankane/onnxruntime/src/Vendor.php'; OnnxRuntime\Vendor::check();" \
    && rm -rf vendor/ankane/onnxruntime/lib/*/include
COPY backend+flutter/greenhouse_api/ ./
# Front controller Symfony (gardé dans docker/ dans le dépôt)
COPY backend+flutter/greenhouse_api/docker/index.php ./public/index.php
COPY backend+flutter/greenhouse_api/docker/apache-vhost.conf /etc/apache2/sites-enabled/greenhouse.conf
COPY backend+flutter/greenhouse_api/docker/entrypoint.sh /usr/local/bin/entrypoint.sh

RUN rm -f .env.local .env.*.local config/jwt/*.pem \
    && composer dump-autoload --optimize --no-dev --classmap-authoritative \
    && php bin/console assets:install public --no-interaction \
    && sed -i 's/\r$//' /usr/local/bin/entrypoint.sh && chmod +x /usr/local/bin/entrypoint.sh \
    && mkdir -p var config/jwt && chown -R www-data:www-data var config/jwt

EXPOSE 10000
HEALTHCHECK --interval=30s --timeout=5s --start-period=40s CMD curl -fs http://localhost:${PORT}/api/health || exit 1
CMD ["/usr/local/bin/entrypoint.sh"]

# ---------- 2) Application Flutter Web ----------
FROM ghcr.io/cirruslabs/flutter:stable AS web
ARG EXTRA_CA_B64
RUN if [ -n "$EXTRA_CA_B64" ]; then echo "$EXTRA_CA_B64" | base64 -d > /usr/local/share/ca-certificates/extra.crt && update-ca-certificates; fi
WORKDIR /app
COPY backend+flutter/verdia_app/pubspec.yaml backend+flutter/verdia_app/pubspec.lock ./
RUN flutter pub get
COPY backend+flutter/verdia_app/ ./
RUN flutter build web --release --base-href /app/

# ---------- 3) Image finale : API + Web ----------
FROM api AS full
COPY --from=web --chown=www-data:www-data /app/build/web ./public/app
