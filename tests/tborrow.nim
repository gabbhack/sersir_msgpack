import std/[assertions, result]
import sersir/derive
import sersir_msgpack

proc firstChar(data: openArray[char]): uint {.raises: SerdeFailure.} =
  if data.len == 0: reject(invalidValue, "empty id")
  result = cast[uint](addr data[0])
proc firstByte(data: openArray[byte]): uint {.raises: SerdeFailure.} =
  if data.len == 0: reject(invalidValue, "empty payload")
  result = cast[uint](addr data[0])
proc textAddr[D: Deserializer](d: var D): uint {.raises: SerdeFailure.} = d.readChars(firstChar)
proc binaryAddr[D: Deserializer](d: var D): uint {.raises: SerdeFailure.} = d.readByteSlice(firstByte)

serde:
  type
    Capture = object
      t {.deserializeWith(textAddr).}: uint
      b {.deserializeWith(binaryAddr).}: uint
      id: int
    Row[T, B] = object
      t: T
      b: B
      id: int

let framed = @[0'u8, 0x83, 161, 116, 161, 97, 161, 98, 196, 2, 0, 255, 162, 105, 100, 7, 0]
let wire = framed.toOpenArray(1, framed.len-2)
case fromMsgPack(wire, Capture)
of Ok(v):
  assert v.t == cast[uint](addr framed[5])
  assert v.b == cast[uint](addr framed[10])
  assert v.id == 7
of Err(e): assert false, e.message
let fail = fromMsgPack([0x81'u8, 161, 116, 160], Capture).error(default(SerdeError))
assert fail.kind == invalidValue and fail.path == "/t"
case fromMsgPackBorrowed(wire, Row[TextSpan, ByteSpan])
of Ok(doc):
  assert doc[doc.value.t] == "a" and doc[doc.value.b] == [0'u8, 255]
  assert doc.value.id == 7
  assert toMsgPack(doc).get(@[]) == @wire
  assert toMsgPack(doc.value).error(default(SerdeError)).kind == unsupportedValue
of Err(e): assert false, e.message
assert fromMsgPack(wire, Row[TextSpan, ByteSpan]).error(default(SerdeError)).kind == unsupportedValue
let messages = @[0x92'u8, 0x92, 0xa0, 0xc4, 0, 0x92, 0xa1, 120, 0xc4, 1, 193]
case fromMsgPackBorrowed(messages, seq[(TextSpan, ByteSpan)])
of Ok(doc):
  assert doc[doc.value[0][0]].len == 0 and doc[doc.value[0][1]].len == 0
  assert doc[doc.value[1][0]] == "x" and doc[doc.value[1][1]] == [193'u8]
  assert toMsgPack(doc).get(@[]) == messages
of Err(e): assert false, e.message
