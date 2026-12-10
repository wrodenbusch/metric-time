#!/bin/sh
# libs/js: the bigint core through the public exports of src/index.ts, run by bun.
exec bun "$(dirname "$0")/js-batch.mjs"
