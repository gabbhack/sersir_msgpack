#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
for backend in c n; do
  echo "backend=$backend"
  "${NIMONY:-nimony}" --silentMake "$backend" -d:release -d:nimTypeNames --mm:./bench/counted.nim \
    --nimcache:"$tmp/cache" --path:src --path:"${SERSIR:-../sersir}/src" -r bench/records.nim
done
