#!/usr/bin/env bash
set -euo pipefail

PORT="${PORT:-8080}"
sed -ri "s/Listen [0-9]+/Listen ${PORT}/g" /etc/apache2/ports.conf
sed -ri "s/<VirtualHost \*:[0-9]+>/<VirtualHost *:${PORT}>/g" /etc/apache2/sites-available/000-default.conf

mkdir -p storage/framework/sessions storage/framework/views storage/framework/cache/data storage/logs bootstrap/cache
chown -R www-data:www-data storage bootstrap/cache

# Normalize APP_KEY so platforms that inject a random secret (e.g. Render generateValue) work seamlessly with Laravel AES-256-CBC.
if [ -z "${APP_KEY:-}" ]; then
    export APP_KEY="base64:$(openssl rand -base64 32)"
elif [[ "$APP_KEY" != base64:* ]] && [ "${#APP_KEY}" -ne 32 ]; then
    export APP_KEY="base64:$(printf '%s' "$APP_KEY" | openssl dgst -sha256 -binary | base64)"
fi

php artisan package:discover --ansi || true
php artisan config:clear
php artisan config:cache
php artisan route:cache

if [ "${RUN_MIGRATIONS:-true}" = "true" ]; then
    for attempt in 1 2 3 4 5; do
        if php artisan migrate --force --no-interaction; then
            break
        fi
        echo "Migration attempt ${attempt} failed; retrying in 3s..."
        sleep 3
        if [ "$attempt" -eq 5 ]; then
            echo "Migrations failed after 5 attempts." >&2
            exit 1
        fi
    done
fi

if [ "${DB_CONNECTION:-}" = "sqlite" ] && [ -n "${DB_DATABASE:-}" ] && [ -f "${DB_DATABASE}" ]; then
    chown www-data:www-data "${DB_DATABASE}"
    chmod 664 "${DB_DATABASE}"
fi

exec apache2-foreground
