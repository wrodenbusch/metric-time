#!/bin/sh
# Elixir batch driver for crosscheck.py: builds the core (without the optional Ecto and
# Jason dependencies, so no network is needed) in a scratch copy inside the
# official elixir image and runs the CLI's batch mode.
exec docker run --rm -i -u "$(id -u):$(id -g)" -e HOME=/tmp -e MIX_HOME=/tmp/mix -e LANG=C.UTF-8 -e ELIXIR_ERL_OPTIONS="+fnu" -v "$(cd "$(dirname "$0")/../../../.." && pwd)":/w:ro -w /tmp elixir:latest sh -c 'mkdir /tmp/e && cp -r /w/libs/elixir/lib /w/libs/elixir/mix.exs /tmp/e/ && cd /tmp/e && grep -v -E "ecto|jason|postgrex" mix.exs > m && mv m mix.exs && MIX_ENV=prod mix compile >/dev/null 2>&1 && MIX_ENV=prod mix run --no-compile -e "EarthMetricTime.CLI.main([\"batch\"])"'
