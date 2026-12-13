# syntax=docker/dockerfile:1

#
# MariaDB dependencies build step
#
FROM mariadb:lts-noble AS mariadb

#
# Built-in docs build step
#
FROM ghcr.io/azuracast/azuracast.com:builtin@sha256:f7c41278613d113375ca285ba85f770c6f1daf2a08d8a3da42540389b15a2647 AS docs

#
# Icecast-KH with AzuraCast customizations build step
#
FROM ghcr.io/azuracast/icecast-ac:2026-11-30 AS icecast

#
# PHP Extension Installer build step
#
FROM mlocati/php-extension-installer AS php-extension-installer

#
# Shared build helper scripts (prepare/cleanup/etc.), without util/docker/common/scripts,
# so that editing runtime scripts like my_init doesn't invalidate every install layer.
#
FROM scratch AS build-common

COPY ./util/docker/common/*.sh /

# ---

FROM scratch AS dependencies

# Add PHP extension installer tool
COPY --from=php-extension-installer /usr/bin/install-php-extensions /usr/local/bin/

# Add MariaDB dependencies
COPY --from=mariadb /usr/local/bin/healthcheck.sh /usr/local/bin/db_healthcheck.sh
COPY --from=mariadb /usr/local/bin/docker-entrypoint.sh /usr/local/bin/db_entrypoint.sh

# Add Icecast
COPY --from=icecast /usr/local/bin/icecast /usr/local/bin/icecast
COPY --from=icecast /usr/local/share/icecast /usr/local/share/icecast

#
# Final build image
#
FROM php:8.5.13-fpm-trixie AS pre-final

ENV TZ="UTC" \
    LANGUAGE="en_US.UTF-8" \
    LC_ALL="en_US.UTF-8" \
    LANG="en_US.UTF-8" \
    LC_TYPE="en_US.UTF-8"

COPY --link --from=dependencies / /

# Run base build process
RUN --mount=type=bind,from=build-common,target=/bd_build,rw \
    bash /bd_build/prepare.sh && \
    bash /bd_build/add_user.sh && \
    bash /bd_build/cleanup.sh

# Build each set of dependencies in their own step for cacheability.
# Each step only mounts its own setup scripts; the service's runtime scripts and
# configuration files are installed afterwards by util/docker/config.sh.
RUN --mount=type=bind,from=build-common,target=/bd_build,rw \
    --mount=type=bind,source=./util/docker/supervisor/setup.sh,target=/bd_build/supervisor/setup.sh \
    --mount=type=bind,source=./util/docker/supervisor/setup,target=/bd_build/supervisor/setup \
    bash /bd_build/supervisor/setup.sh && \
    bash /bd_build/cleanup.sh

RUN --mount=type=bind,from=build-common,target=/bd_build,rw \
    --mount=type=bind,source=./util/docker/stations/setup.sh,target=/bd_build/stations/setup.sh \
    --mount=type=bind,source=./util/docker/stations/setup,target=/bd_build/stations/setup \
    bash /bd_build/stations/setup.sh && \
    bash /bd_build/cleanup.sh

RUN --mount=type=bind,from=build-common,target=/bd_build,rw \
    --mount=type=bind,source=./util/docker/web/setup.sh,target=/bd_build/web/setup.sh \
    --mount=type=bind,source=./util/docker/web/setup,target=/bd_build/web/setup \
    bash /bd_build/web/setup.sh && \
    bash /bd_build/cleanup.sh

RUN --mount=type=bind,from=build-common,target=/bd_build,rw \
    --mount=type=bind,source=./util/docker/mariadb/setup.sh,target=/bd_build/mariadb/setup.sh \
    --mount=type=bind,source=./util/docker/mariadb/setup,target=/bd_build/mariadb/setup \
    bash /bd_build/mariadb/setup.sh && \
    bash /bd_build/cleanup.sh

RUN --mount=type=bind,from=build-common,target=/bd_build,rw \
    --mount=type=bind,source=./util/docker/redis/setup.sh,target=/bd_build/redis/setup.sh \
    --mount=type=bind,source=./util/docker/redis/setup,target=/bd_build/redis/setup \
    bash /bd_build/redis/setup.sh && \
    bash /bd_build/cleanup.sh

# Install AzuraCast's scripts, startup scripts, services and config templates.
RUN --mount=type=bind,source=./util/docker,target=/bd_build \
    bash /bd_build/config.sh

RUN --mount=type=bind,from=build-common,target=/bd_build,rw \
    bash /bd_build/chown_dirs.sh

# Add built-in docs
COPY --from=docs --chown=azuracast:azuracast /dist /var/azuracast/docs

USER azuracast

RUN touch /var/azuracast/.docker

USER root

VOLUME "/var/azuracast/stations"
VOLUME "/var/azuracast/backups"
VOLUME "/var/lib/mysql"
VOLUME "/var/azuracast/storage/acme"
VOLUME "/var/azuracast/storage/geoip"
VOLUME "/var/azuracast/storage/rsas"
VOLUME "/var/azuracast/storage/sftpgo"
VOLUME "/var/azuracast/storage/shoutcast2"
VOLUME "/var/azuracast/storage/stereo_tool"
VOLUME "/var/azuracast/storage/uploads"

EXPOSE 80 443 2022

# Sensible default environment variables.
ENV LANG="en_US.UTF-8" \
    PATH="${PATH}:/var/azuracast/storage/shoutcast2" \
    APPLICATION_ENV="production" \
    MYSQL_HOST="localhost" \
    MYSQL_PORT=3306 \
    MYSQL_USER="azuracast" \
    MYSQL_PASSWORD="azur4c457" \
    MYSQL_DATABASE="azuracast" \
    ENABLE_REDIS="true" \
    REDIS_HOST="localhost" \
    REDIS_PORT=6379 \
    REDIS_DB=0 \
    NGINX_RADIO_PORTS="default" \
    NGINX_WEBDJ_PORTS="default" \
    COMPOSER_PLUGIN_MODE="false" \
    ADDITIONAL_MEDIA_SYNC_WORKER_COUNT=0 \
    PROFILING_EXTENSION_ENABLED=0 \
    PROFILING_EXTENSION_ALWAYS_ON=0 \
    PROFILING_EXTENSION_HTTP_KEY=dev \
    PROFILING_EXTENSION_HTTP_IP_WHITELIST=* \
    ENABLE_WEB_UPDATER="true"

#
# Development Build
#
FROM pre-final AS development

# Dev build step
COPY ./util/docker/common /bd_build/
COPY ./util/docker/dev /bd_build/dev

RUN bash /bd_build/dev/setup.sh \
    && bash /bd_build/cleanup.sh \
    && rm -rf /bd_build

USER azuracast

WORKDIR /var/azuracast/www

COPY --chown=azuracast:azuracast . .

RUN composer install --no-ansi --no-interaction \
    && composer clear-cache

RUN npm ci --include=dev \
    && npm cache clean --force

USER root

# Sensible default environment variables.
ENV APPLICATION_ENV="development" \
    PROFILING_EXTENSION_ENABLED=1 \
    ENABLE_WEB_UPDATER="false"

# Entrypoint and default command
ENTRYPOINT ["tini", "--", "/usr/local/bin/my_init"]
CMD ["--no-main-command"]

#
# Final build (Just environment vars and squishing the FS)
#
FROM pre-final AS final

USER azuracast

WORKDIR /var/azuracast/www

# Install Composer dependencies in their own layer, so that changes to the application
# code don't invalidate it and re-download every package. Plugin composer.json files are
# included because the merge plugin reads them during install.
COPY --chown=azuracast:azuracast composer.json composer.lock ./
COPY --chown=azuracast:azuracast plugins/ ./plugins/

RUN --mount=type=cache,target=/var/azuracast/.composer/cache,uid=1000,gid=1000 \
    composer install --no-dev --no-ansi --no-autoloader --no-interaction

COPY --chown=azuracast:azuracast . .

RUN composer dump-autoload --optimize --classmap-authoritative

USER root

# Entrypoint and default command
ENTRYPOINT ["tini", "--", "/usr/local/bin/my_init"]
CMD ["--no-main-command"]
