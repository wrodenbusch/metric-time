#!/bin/sh
# Batch-protocol driver for libs/java (core module, no dependencies): compiles the library's
# sources and java/JavaBatch.java with javac in the official Maven/Temurin 21 image (cached in
# /tmp/emt-java-batch), then answers stdin in one JVM.
set -e
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../../.." && pwd)
out=${EMT_JAVA_BATCH_DIR:-/tmp/emt-java-batch}
mkdir -p "$out"
exec docker run --rm -i --name "emt-cc-java-$$" -u "$(id -u):$(id -g)" -e HOME=/tmp \
  --entrypoint "" -v "$root":/w:ro -v "$out":/out -w /w maven:3-eclipse-temurin-21 sh -c '
    if [ ! -f /out/JavaBatch.class ] || [ -n "$(find /w/libs/java/emt/src/main /w/libs/cpp/tests/drivers/java -newer /out/JavaBatch.class -name "*.java")" ]; then
      javac --release 8 -nowarn -d /out $(find /w/libs/java/emt/src/main/java -name "*.java") /w/libs/cpp/tests/drivers/java/JavaBatch.java >&2
    fi
    exec java -cp /out JavaBatch'
