#!/bin/sh
# libs/js millisecond path (ms.*), whole-millisecond instants only, run by bun.
exec bun "$(dirname "$0")/js-ms-batch.mjs"
