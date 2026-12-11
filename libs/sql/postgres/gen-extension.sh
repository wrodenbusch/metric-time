#!/bin/sh
# Writes the extension script sql/emt--<version>.sql from the plain script emt.sql:
# drops the lines between "-- BEGIN plain-script-only" and "-- END plain-script-only"
# (transaction, schema creation and the ownership check, which CREATE EXTENSION does itself)
# and adds the usual guard against running the extension script through psql.
#   ./gen-extension.sh [version]          default 0.1.0
set -eu
cd "$(dirname "$0")"
v="${1:-0.1.0}"
mkdir -p sql
{
    printf '%s\n' "-- GENERATED from emt.sql by gen-extension.sh; do not edit. Extension script for emt $v."
    printf '%s\n' '\echo Use "CREATE EXTENSION emt" to load this file. \quit'
    sed '/^-- BEGIN plain-script-only$/,/^-- END plain-script-only$/d' emt.sql
} > "sql/emt--$v.sql.tmp"
mv "sql/emt--$v.sql.tmp" "sql/emt--$v.sql"
