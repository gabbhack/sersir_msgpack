## Hand-written fixmap, fixstr, bin8 and integer bytes. No writer as oracle.
import checkcalls, std/[assertions, opt]
import sersir, sersir_msgpack, readerpolicy

type
  Box[T] {.serde(transparent).} = object
    inner: T
  Header = ref object of RootObj
    id {.aliases("x").}: Box[int]
  Data[T, B] {.flattenable.} = object of Header
    t: Box[T]
    b: Box[B]
  Row[T, B] {.serde(denyUnknownFields).} = object
    data {.flatten.}: Data[T, B]
    tag {.defaultValue.}: Opt[int]

let wire = @[0x84'u8, 162, 105, 100, 7, 161, 116, 161, 97, 161, 98, 196, 2, 0, 255, 163, 116, 97, 103, 192]
let alias = [0x83'u8, 161, 98, 196, 2, 0, 255, 161, 116, 161, 97, 161, 120, 7]
let value = must(fromMsgPack(alias, Box[Row[string, seq[byte]]]))
assert value.inner.tag.isNone and value.inner.data.id.inner == 7
assert must(toMsgPack(value)) == wire
assert must(fromMsgPack([0xc0'u8], Box[Opt[int]])).inner.isNone
try:
  let doc = fromMsgPackBorrowed(wire, Box[Row[TextSpan, ByteSpan]])
  let text = doc[doc.value.inner.data.t.inner]
  let data = doc[doc.value.inner.data.b.inner]
  assert cast[uint](addr text[0]) == cast[uint](addr wire[8])
  assert cast[uint](addr data[0]) == cast[uint](addr wire[13])
  assert must(toMsgPack(doc)) == wire
  assert rejected(toMsgPack(doc.value)).path == "/t"
except SerdeFailure as failure: panic diagnostic(failure).message

template fails(input, error, pathName: untyped) {.untyped.} =
  block:
    let e = rejected(fromMsgPack(input, Box[Row[string, seq[byte]]]))
    assert e.kind == error and e.path == pathName
fails([0x82'u8, 162, 105, 100, 7, 161, 120, 7], duplicateField, "/x")
fails([0x81'u8, 161, 120, 194], wrongType, "/x")
fails([0x81'u8, 161, 120, 1], missingField, "/t")
fails([0x81'u8, 161, 121, 1], unknownField, "/y")
fails(wire & @[0'u8], trailingData, "")
for i in 0 ..< wire.len:
  let e = rejected(fromMsgPack(wire.toOpenArray(0, i - 1), Box[Row[string, seq[byte]]]))
  assert e.message.len != 0

# The imported consumesPresence overload must not bypass the guard.
# A present option only peeks, in both owned and borrowed mode.
type
  Base = ref object of RootObj
  Chain {.serde(transparent).} = ref object of Base
    next: Opt[Chain]
  Parent {.serde.} = object
    link: Box[Chain]
  ReadBox[T] {.deserialize(transparent).} = object
    inner: T
  Indirect[T] {.deserialize(transparent).} = ref object
    next: Opt[ReadBox[Indirect[T]]]
assert must(fromMsgPack([0xc0'u8], Chain)).next.isNone
assert rejected(fromMsgPack([1'u8], Chain)).kind == unsupportedValue
assert must(fromMsgPackBorrowed([0xc0'u8], Chain)).value.next.isNone
assert rejected(fromMsgPackBorrowed([1'u8], Chain)).kind == unsupportedValue
let bad = rejected(fromMsgPack([0x81'u8, 164, 108, 105, 110, 107, 1], Parent))
assert bad.kind == unsupportedValue and bad.path == "/link"
assert rejected(fromMsgPack([1'u8], Indirect[int])).kind == unsupportedValue
assert must(fromMsgPack([0xc0'u8], Indirect[int])).next.isNone
