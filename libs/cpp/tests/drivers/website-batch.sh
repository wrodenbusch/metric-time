#!/bin/sh
# The website's JS core (/home/will/emt/assets/emt.js, override with $EMT_SITE_JS), run by node.
exec node "$(dirname "$0")/website-batch.mjs"
