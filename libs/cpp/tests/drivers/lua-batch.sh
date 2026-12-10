#!/bin/sh
# Lua batch driver for crosscheck.py. Needs a local image emt-lua-dev:local
# (debian:stable-slim + lua5.1 lua5.3 lua5.4 luajit). The interpreter is chosen with
# the EMT_LUA environment variable (default lua5.4).
exec docker run --rm -i -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$(cd "$(dirname "$0")/../../../.." && pwd)":/w:ro -w /w/libs/lua emt-lua-dev:local "${EMT_LUA:-lua5.4}" bin/emt.lua batch
