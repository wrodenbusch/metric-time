#!/bin/sh
# Runs INSIDE the .NET SDK container (see run.sh). Packs both packages, then installs them from a
# local folder into fresh projects created outside the repository tree, and runs them.
set -eu
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
pkgs=/tmp/emt-pkgs; work=/tmp/emt-smoke
rm -rf "$pkgs" "$work"; mkdir -p "$pkgs"
cd /w/libs/dotnet
dotnet pack -c Release -p:ContinuousIntegrationBuild=true -o "$pkgs" src/EarthMetricTime/EarthMetricTime.csproj >/tmp/pack.log 2>&1 || { cat /tmp/pack.log; exit 1; }
dotnet pack -c Release -p:ContinuousIntegrationBuild=true -o "$pkgs" src/EarthMetricTime.NodaTime/EarthMetricTime.NodaTime.csproj >>/tmp/pack.log 2>&1 || { cat /tmp/pack.log; exit 1; }
ls "$pkgs"
cp -r /w/libs/dotnet/tests/package-smoke/src "$work"
# Only the local folder (for the two packages under test) and nuget.org (for their dependencies);
# a private global-packages folder so that nothing cached from an earlier build can be picked up.
cat > "$work/nuget.config" <<XML
<?xml version="1.0" encoding="utf-8"?>
<configuration>
  <packageSources>
    <clear />
    <add key="local" value="$pkgs" />
    <add key="nuget.org" value="https://api.nuget.org/v3/index.json" />
  </packageSources>
  <packageSourceMapping>
    <packageSource key="local"><package pattern="EarthMetricTime" /><package pattern="EarthMetricTime.*" /></packageSource>
    <packageSource key="nuget.org"><package pattern="*" /></packageSource>
  </packageSourceMapping>
  <config><add key="globalPackagesFolder" value="$work/.packages" /></config>
</configuration>
XML
cd "$work"
fail=0
check() {  # name, expected core asset framework, expected noda asset framework
    out="$work/$1.out"
    dotnet run -c Release --project "$1/$1.csproj" > "$out" 2>"$work/$1.err" || { echo "FAIL $1: did not build or run"; cat "$work/$1.err" "$out"; fail=1; return; }
    if head -n 14 "$out" | diff -u expected.txt - >/dev/null; then echo "ok   $1: 14 API result lines match"; else echo "FAIL $1: output differs"; head -n 14 "$out" | diff -u expected.txt - || true; fail=1; fi
    for want in "core_asset=$2" "noda_asset=$3"; do
        if grep -qxF "$want" "$out"; then echo "ok   $1: $want"; else echo "FAIL $1: expected $want, got:"; grep asset "$out"; fail=1; fi
    done
}
check App ".NETCoreApp,Version=v8.0" ".NETCoreApp,Version=v8.0"
check AppNsAsset ".NETStandard,Version=v2.0" ".NETStandard,Version=v2.0"
# NsLib can only see netstandard2.0: prove which package assets NuGet resolved for it.
for a in "EarthMetricTime/0.1.0" "EarthMetricTime.NodaTime/0.1.0"; do
    dll="lib/netstandard2.0/$(echo "$a" | cut -d/ -f1).dll"
    if grep -q "\"$dll\"" NsLib/obj/project.assets.json; then echo "ok   NsLib resolved $a -> $dll"; else echo "FAIL NsLib did not resolve $dll"; fail=1; fi
done
grep -q "$work/.packages" NsLib/obj/project.assets.json && ls -d "$work"/.packages/earthmetrictime/0.1.0 "$work"/.packages/earthmetrictime.nodatime/0.1.0 >/dev/null && echo "ok   both packages were restored from the local folder into a private package cache"
# Licence texts and expression ship inside both packages (checked in NuGet's extracted copy; no unzip in the image).
for p in earthmetrictime earthmetrictime.nodatime; do
    d="$work/.packages/$p/0.1.0"
    for f in LICENSE-MIT LICENSE-APACHE README.md; do
        if [ -f "$d/$f" ]; then echo "ok   $p ships $f"; else echo "FAIL $p is missing $f"; fail=1; fi
    done
    if grep -q '<license type="expression">MIT OR Apache-2.0</license>' "$d/$p.nuspec"; then echo "ok   $p nuspec licence MIT OR Apache-2.0"; else echo "FAIL $p nuspec has no licence"; fail=1; fi
    if grep -q '<repository type="git" url="https://github.com/wrodenbusch/metric-time"' "$d/$p.nuspec"; then echo "ok   $p nuspec repository URL"; else echo "FAIL $p nuspec repository"; grep repository "$d/$p.nuspec"; fail=1; fi
done
ls "$pkgs"/*.snupkg >/dev/null 2>&1 && echo "ok   symbol packages (.snupkg) produced" || { echo "FAIL no .snupkg"; fail=1; }
[ "$fail" = 0 ] && echo "PACKAGE SMOKE TEST PASSED" || { echo "PACKAGE SMOKE TEST FAILED"; exit 1; }
