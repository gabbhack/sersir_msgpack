#!/bin/sh
# Replay external fixtures, never output produced by the adapter under test.
set -eu
cd "$(dirname "$0")/.."
root=$PWD
core=$(cd "${SERSIR:-../sersir}" && pwd)
compiler=$(realpath "$(command -v "${NIMONY:-nimony}")")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
for backend in c n; do
  mkdir "$tmp/$backend"
  cd "$tmp/$backend"
  xz -dc "$root/tests/fixtures/python.msgpack.xz" > python.msgpack
  cp "$root/tests/fixtures/event.msgpack" .
  "$compiler" --silentMake "$backend" -r -d:release --path:"$root/src" --path:"$core/src" \
    --nimcache:"$tmp/cache" "$root/tests/interop.nim"
  cmp python.msgpack returned.msgpack
  cmp "$root/tests/fixtures/expected.msgpack" nimony.msgpack
  echo "$backend: 144 external fixtures and typed exchange OK"
done
