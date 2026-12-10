#!/bin/sh
# Batch-protocol driver for libs/kotlin (JVM target). On first use (or when the library's sources
# are newer than the cached jar) it copies libs/kotlin to /tmp and builds `:emt:jvmJar` with Gradle
# in the official gradle:9.9.3-jdk21 image; then compiles kotlin/KotlinBatch.java against that jar
# and kotlin-stdlib and answers stdin in one JVM. Cache: $EMT_KOTLIN_BATCH_DIR (default /tmp/emt-kotlin-batch).
set -e
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../../.." && pwd)
cache=${EMT_KOTLIN_BATCH_DIR:-/tmp/emt-kotlin-batch}
mkdir -p "$cache/gh" "$cache/classes"
jar="$cache/src/emt/build/libs/emt-jvm-0.1.0.jar"
dock() {
  docker run --rm --name "emt-cc-kotlin-$$-$1" -u "$(id -u):$(id -g)" -e HOME=/tmp -e GRADLE_USER_HOME=/cache/gh \
    --entrypoint "" -v "$root":/w:ro -v "$cache":/cache gradle:9.9.3-jdk21 sh -c "$2"
}
if [ ! -f "$jar" ] || [ -n "$(find "$root/libs/kotlin/emt/src" -newer "$jar" -name '*.kt')" ]; then
  rm -rf "$cache/src" "$cache/classes/KotlinBatch.class"
  mkdir -p "$cache/src"
  (cd "$root/libs/kotlin" && tar --exclude=./emt/build --exclude=./.gradle --exclude=./.kotlin -cf - .) | (cd "$cache/src" && tar xf -)
  dock build 'cd /cache/src && gradle -q --no-daemon :emt:jvmJar' </dev/null >&2
fi
exec docker run --rm -i --name "emt-cc-kotlin-$$" -u "$(id -u):$(id -g)" -e HOME=/tmp --entrypoint "" \
  -v "$root":/w:ro -v "$cache":/cache gradle:9.9.3-jdk21 sh -c '
    cp=/cache/src/emt/build/libs/emt-jvm-0.1.0.jar:$(find /cache/gh -name "kotlin-stdlib-2.5.0.jar" | head -1)
    if [ ! -f /cache/classes/KotlinBatch.class ] || [ /w/libs/cpp/tests/drivers/kotlin/KotlinBatch.java -nt /cache/classes/KotlinBatch.class ]; then
      javac -nowarn -cp "$cp" -d /cache/classes /w/libs/cpp/tests/drivers/kotlin/KotlinBatch.java >&2
    fi
    exec java -cp "$cp:/cache/classes" KotlinBatch'
