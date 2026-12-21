#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
compiler=${NIMONY:-nimony}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
run() { "$compiler" --silentMake --path:"$PWD/src" --path:"${SERSIR:-../sersir}/src" --nimcache:"$tmp/cache" "$@"; }
case ${1:-} in
  --check-only|'') ;;
  *) echo "usage: $0 [--check-only]" >&2; exit 2 ;;
esac
for test in tests/t*.nim; do
  echo "$test"
  run check "$test"
  if [ "${1:-}" = --check-only ]; then continue; fi
  for backend in c n; do
    run "$backend" -r "$test"
    run "$backend" -d:release -r "$test"
  done
done

reject() {
  file="$tmp/$1.nim"
  cat > "$file"
  if run check "$file" > "$tmp/log" 2>&1 || ! grep -Fq "$2" "$tmp/log"; then
    echo "Expected diagnostic for $1: $2" >&2
    cat "$tmp/log" >&2
    exit 1
  fi
  echo "rejected $1"
}
reject escapeDocument "borrow of 'input' escapes the proc" <<'NIM'
import sersir_msgpack
proc parse(): Result[Borrowed[TextSpan, byte], SerdeError] =
  var input = @[0xa1'u8, 120]
  result = fromMsgPackBorrowed(input, TextSpan)
discard parse()
NIM
reject changeInput "'input' is borrowed and cannot be mutated" <<'NIM'
import sersir_msgpack
proc change() =
  var input = @[0xc4'u8, 1, 120]
  case fromMsgPackBorrowed(input, ByteSpan)
  of Ok(doc):
    input.add 0'u8
    discard doc[doc.value]
  else: discard
change()
NIM
reject changeText 'cannot mutate text' <<'NIM'
import sersir_msgpack
let input = [0xa1'u8, 120]
case fromMsgPackBorrowed(input, TextSpan)
of Ok(doc):
  var text = doc[doc.value]
  text[0] = 'a'
else: discard
NIM
reject changeBytes 'cannot mutate data' <<'NIM'
import sersir_msgpack
let input = [0xc4'u8, 1, 120]
case fromMsgPackBorrowed(input, ByteSpan)
of Ok(doc):
  var data = doc[doc.value]
  data[0] = 9
else: discard
NIM
reject escapeText "borrow of 'doc' escapes its scope" <<'NIM'
import sersir_msgpack
proc parse(): openArray[char] =
  let input = [0xa1'u8, 120]
  case fromMsgPackBorrowed(input, TextSpan)
  of Ok(doc): result = doc[doc.value]
  else: panic "invalid"
discard parse()
NIM

if [ "${1:-}" != --check-only ]; then tests/interop.sh; fi
