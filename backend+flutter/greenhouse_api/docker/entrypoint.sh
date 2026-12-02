#!/bin/sh
# Démarrage du conteneur (Render) : clés JWT, migrations, cache, puis Apache.
set -e
cd /var/www/html

mkdir -p config/jwt var
if [ -n "$JWT_PRIVATE_KEY_B64" ] && [ -n "$JWT_PUBLIC_KEY_B64" ]; then
    echo "$JWT_PRIVATE_KEY_B64" | base64 -d > config/jwt/private.pem
    echo "$JWT_PUBLIC_KEY_B64" | base64 -d > config/jwt/public.pem
fi
php bin/console lexik:jwt:generate-keypair --skip-if-exists --no-interaction

if [ "${RUN_MIGRATIONS:-1}" = "1" ]; then
    php bin/console doctrine:migrations:migrate --no-interaction --allow-no-migration
fi

php bin/console cache:clear --no-warmup
php bin/console cache:warmup
chown -R www-data:www-data var config/jwt

exec apache2-foreground
