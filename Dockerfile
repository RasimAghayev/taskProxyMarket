# The production image of taskProxyMarket: php-fpm and nginx under supervisord, as the
# non-root www-data user (uid 82), serving HTTP on port 8080. Base images are pinned by digest.

# Composer dependencies, without the dev tools.
FROM composer:2.11.3@sha256:7300b1d7254fa3d1db0d6b30f006f7898fc768f28db6720607cb66e59566032f AS vendor
WORKDIR /var/www
COPY composer.json composer.lock ./
RUN composer install --no-dev --no-scripts --no-autoloader --prefer-dist --no-interaction --ignore-platform-req=ext-pdo_pgsql
COPY . .
RUN composer dump-autoload --optimize --no-dev --no-interaction

FROM php:8.5.13-fpm-alpine3.25@sha256:cb7b14ce4f380d9c3785a6a5c88fb1624026bdf6c907c5620605809cc541adc5 AS app

COPY --from=mlocati/php-extension-installer:2.13.4@sha256:584fcc217b94a10187367552f6571cd8680ee4bf22bd752f1087a7d55e35e7de /usr/bin/install-php-extensions /usr/local/bin/
RUN install-php-extensions pdo_pgsql pdo_mysql opcache \
    && apk add --no-cache nginx supervisor

# php-fpm pool sizing; php-fpm expands these variables when it reads the pool file.
ENV FPM_PM_MAX_CHILDREN=20 \
    FPM_PM_START_SERVERS=2 \
    FPM_PM_MIN_SPARE_SERVERS=1 \
    FPM_PM_MAX_SPARE_SERVERS=3 \
    APP_NAME="Task Proxy Market" \
    APP_ENV=production \
    APP_DEBUG=false \
    LOG_CHANNEL=stderr

COPY docker/zzz-app.conf /usr/local/etc/php-fpm.d/zzz-app.conf
COPY docker/nginx.conf /etc/nginx/nginx.conf
COPY docker/default.conf /etc/nginx/conf.d/default.conf
COPY docker/supervisord.conf /etc/supervisord.conf

WORKDIR /var/www
COPY --from=vendor --chown=www-data:www-data /var/www /var/www
RUN chmod -R ug+rwX storage bootstrap/cache

USER www-data
EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD wget -q -O /dev/null http://127.0.0.1:8080/ || exit 1

CMD ["/usr/bin/supervisord", "-n", "-c", "/etc/supervisord.conf"]
