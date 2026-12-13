#!/bin/bash
# Installs AzuraCast's own scripts and configuration files into the image.
#
# This runs in its own (cheap) Docker layer after all of the package/tool installation
# layers, so editing a script, startup script, supervisor service or config template
# only rebuilds this layer instead of every installation layer after it.
#
# Expects the whole util/docker directory to be mounted at /bd_build.
set -e
set -x

# Common
cp -rT /bd_build/common/scripts/ /usr/local/bin

# Supervisor
cp /bd_build/supervisor/supervisor/supervisord*.conf /etc/supervisor/

# Stations: common AzuraCast Liquidsoap functions
mkdir -p /var/azuracast/liquidsoap
cp /bd_build/stations/liquidsoap/* /var/azuracast/liquidsoap
chown -R azuracast:azuracast /var/azuracast/liquidsoap

# Web
cp -rT /bd_build/web/scripts/ /usr/local/bin
cp -rT /bd_build/web/startup_scripts/. /etc/my_init.d/
cp -rT /bd_build/web/service.full/. /etc/supervisor/full.conf.d/

cp /bd_build/web/php/php.ini.tmpl /usr/local/etc/php/php.ini.tmpl
cp /bd_build/web/php/www.conf.tmpl /usr/local/etc/php-fpm.conf.tmpl

cp /bd_build/web/nginx/proxy_params.conf /etc/nginx/proxy_params
cp /bd_build/web/nginx/nginx.conf.tmpl /etc/nginx/nginx.conf.tmpl
cp /bd_build/web/nginx/azuracast.conf.tmpl /etc/nginx/azuracast.conf.tmpl

cp /bd_build/web/centrifugo/config.toml.tmpl /var/azuracast/centrifugo/config.toml.tmpl

mkdir -p /etc/cron.d/
cp -r /bd_build/web/cron/. /etc/cron.d/

cp /bd_build/web/sftpgo/sftpgo.json /var/azuracast/sftpgo/sftpgo.json
chown -R azuracast:azuracast /var/azuracast/sftpgo

# MariaDB
cp -rT /bd_build/mariadb/scripts/ /usr/local/bin
cp -rT /bd_build/mariadb/startup_scripts/. /etc/my_init.d/
cp -rT /bd_build/mariadb/service.minimal/. /etc/supervisor/minimal.conf.d/

cp /bd_build/mariadb/mariadb/db.sql /docker-entrypoint-initdb.d/00-azuracast.sql
cp /bd_build/mariadb/mariadb/db.cnf.tmpl /etc/mysql/db.cnf.tmpl

# Redis (Valkey)
cp -rT /bd_build/redis/startup_scripts/. /etc/my_init.d/
cp -rT /bd_build/redis/service.minimal/. /etc/supervisor/minimal.conf.d/

cp /bd_build/redis/redis/redis.conf /etc/valkey/valkey.conf
chown valkey:valkey /etc/valkey/valkey.conf

# Permissions (previously applied by cleanup.sh in each layer)
chmod -R a+x /usr/local/bin
chmod -R +x /etc/my_init.d
