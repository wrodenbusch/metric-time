#!/bin/sh
# PHP library (libs/php) in the official php:8.3-cli image.
root=$(cd "$(dirname "$0")/../../../.." && pwd)
exec docker run --rm -i --name "emt-cc-php-$$" -u "$(id -u):$(id -g)" -e HOME=/tmp \
  -v "$root":/w:ro -w /w php:8.3-cli php -d memory_limit=2G libs/cpp/tests/drivers/php-batch.php
