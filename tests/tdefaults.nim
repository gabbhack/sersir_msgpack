## Defaults in the caller must not initialize the adapter's state.
import checkcalls
import std/[assertions, opt]
import sersir, sersir_msgpack

template default(t: typedesc[int]): int = 1
func default(t: typedesc[bool]): bool = true
func default(t: typedesc[seq[byte]]): seq[byte] = @[9'u8]

assert must(fromMsgPack([42'u8], int)) == 42
try:
  let doc = fromMsgPackBorrowed([42'u8], int)
  assert doc.value == 42
  assert must(toMsgPack(doc)) == @[42'u8]
except SerdeFailure as failure: panic diagnostic(failure).message

# A fresh writer has no pending presence marker.
try:
  let doc = fromMsgPackBorrowed([0xc0'u8], Opt[int])
  assert doc.value.isNone
  assert must(toMsgPack(doc)) == @[0xc0'u8]
except SerdeFailure as failure: panic diagnostic(failure).message

let wire = @[0xa1'u8, 120]
assert rejected(fromMsgPack(wire, TextSpan)).kind == unsupportedValue
try:
  let doc = fromMsgPackBorrowed(wire, TextSpan)
  assert doc[doc.value] == "x"
  assert must(toMsgPack(doc)) == wire
except SerdeFailure as failure: panic diagnostic(failure).message
