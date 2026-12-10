#!/bin/sh
# The emt CLI (os/cli/build/emt; `make -C os/cli` first, or set $EMT_CLI). A process per request.
exec python3 "$(dirname "$0")/cli-batch.py"
