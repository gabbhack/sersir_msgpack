import checkcalls
import std/assertions
import sersir
import sersir_msgpack, sersir_msgpack/reader

proc firstChar(data: openArray[char]): uint {.raises: SerdeFailure.} =
  if data.len == 0: reject(invalidValue, "empty id")
  result = cast[uint](addr data[0])
proc firstByte(data: openArray[byte]): uint {.raises: SerdeFailure.} =
  if data.len == 0: reject(invalidValue, "empty payload")
  result = cast[uint](addr data[0])
type
  TextAddr = object
  BinaryAddr = object
proc deserialize[D: Deserializer](d: var D; t: typedesc[uint]; c: typedesc[TextAddr]): uint {.raises: SerdeFailure.} =
  d.readChars(firstChar)
proc deserialize[D: Deserializer](d: var D; t: typedesc[uint]; c: typedesc[BinaryAddr]): uint {.raises: SerdeFailure.} =
  d.readByteSlice(firstByte)

type
  Capture {.deserialize.} = object
    t {.with(TextAddr).}: uint
    b {.with(BinaryAddr).}: uint
    id: int
  Row[T, B] {.serde.} = object
    t: T
    b: B
    id: int
let framed = @[0'u8, 0x83, 161, 116, 161, 97, 161, 98, 196, 2, 0, 255, 162, 105, 100, 7, 0]
let wire = framed.toOpenArray(1, framed.len-2)
try:
  let v = fromMsgPack(wire, Capture)
  assert v.t == cast[uint](addr framed[5])
  assert v.b == cast[uint](addr framed[10])
  assert v.id == 7
except SerdeFailure as failure: panic diagnostic(failure).message
let fail = rejected(fromMsgPack([0x81'u8, 161, 116, 160], Capture))
assert fail.kind == invalidValue and fail.path == "/t"
try:
  let doc = fromMsgPackBorrowed(wire, Row[TextSpan, ByteSpan])
  assert doc[doc.value.t] == "a" and doc[doc.value.b] == [0'u8, 255]
  assert doc.value.id == 7
  assert must(toMsgPack(doc)) == @wire
  assert rejected(toMsgPack(doc.value)).kind == unsupportedValue
except SerdeFailure as failure: panic diagnostic(failure).message
assert rejected(fromMsgPack(wire, Row[TextSpan, ByteSpan])).kind == unsupportedValue
let messages = @[0x92'u8, 0x92, 0xa0, 0xc4, 0, 0x92, 0xa1, 120, 0xc4, 1, 193]
try:
  let doc = fromMsgPackBorrowed(messages, seq[(TextSpan, ByteSpan)])
  assert doc[doc.value[0][0]].len == 0 and doc[doc.value[0][1]].len == 0
  assert doc[doc.value[1][0]] == "x" and doc[doc.value[1][1]] == [193'u8]
  assert must(toMsgPack(doc)) == messages
except SerdeFailure as failure: panic diagnostic(failure).message

var plain = reader(wire)
assert rejected(sersir.decodeBorrowed(wire, plain, Row[TextSpan, ByteSpan])).kind == unsupportedValue
