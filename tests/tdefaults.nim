## Defaults in the caller must not initialize the adapter's state.
import std/[assertions, opt, result]
import sersir, sersir_msgpack

template default(t: typedesc[int]): int = 1
func default(t: typedesc[bool]): bool = true
func default(t: typedesc[seq[byte]]): seq[byte] = @[9'u8]

assert fromMsgPack([42'u8], int).get(-1) == 42
case fromMsgPackBorrowed([42'u8], int)
of Ok(doc):
  assert doc.value == 42
  assert toMsgPack(doc).get(@[]) == @[42'u8]
of Err(e): assert false, e.message

# A fresh writer has no pending presence marker.
case fromMsgPackBorrowed([0xc0'u8], Opt[int])
of Ok(doc):
  assert doc.value.isNone
  assert toMsgPack(doc).get(@[]) == @[0xc0'u8]
of Err(e): assert false, e.message

let wire = @[0xa1'u8, 120]
assert fromMsgPack(wire, TextSpan).error(default(SerdeError)).kind == unsupportedValue
case fromMsgPackBorrowed(wire, TextSpan)
of Ok(doc):
  assert doc[doc.value] == "x"
  assert toMsgPack(doc).get(@[]) == wire
of Err(e): assert false, e.message
