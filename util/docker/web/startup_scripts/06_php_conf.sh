#!/bin/bash

dockerize -template "/usr/local/etc/php/php.ini.tmpl:/usr/local/etc/php/php.ini" \
  -template "/usr/local/etc/php-fpm.conf.tmpl:/usr/local/etc/php-fpm.conf"

# Recreate the (empty) OPcache file cache directory (see opcache.file_cache in php.ini).
rm -rf /tmp/php_opcache
mkdir -p /tmp/php_opcache
chown azuracast:azuracast /tmp/php_opcache
