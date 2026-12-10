#!/bin/sh
# libs/c (libemt), built from source into /tmp, through its wide (emt_wide_t) API.
# EMT_C_API=int64 drives the int64-nanosecond API instead (see c-batch.c).
set -e
here=$(cd "$(dirname "$0")" && pwd)
lib="$here/../../../c"
out=${TMPDIR:-/tmp}/emt-c-batch-native
mkdir -p "$out"
if [ ! -x "$out/c-batch" ] || [ "$here/c-batch.c" -nt "$out/c-batch" ] || [ "$lib/src/emt.c" -nt "$out/c-batch" ] || [ "$lib/src/emt_adapters.c" -nt "$out/c-batch" ]; then
    cc -std=c99 -O2 -Wall -Wextra -Werror -I"$lib/include" -o "$out/c-batch" "$here/c-batch.c" "$lib/src/emt.c" "$lib/src/emt_adapters.c" >&2
fi
exec "$out/c-batch"
