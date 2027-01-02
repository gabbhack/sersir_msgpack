import checkcalls
import std/[assertions, tables]
import sersir_msgpack/[wire, writer]
import sersir, sersir/[fields, maps]
assert must(toMsgPack(42)) == @[42'u8]
assert must(toMsgPack(-33)) == @[0xd0'u8, 223]
assert must(toMsgPack(1.25'f32)) == @[0xca'u8, 63, 160, 0, 0]
assert must(toMsgPack(@[0'u8, 255])) == @[0xc4'u8, 2, 0, 255]
assert must(toMsgPack(Timestamp(seconds: 0))) == @[0xd6'u8, 255, 0, 0, 0, 0]
var tab = initTable[int, string]()
tab[-2] = "z"
assert must(toMsgPack(tab)) == @[0x81'u8, 254, 161, 122]
type X {.serde.} = object
  x: Table[int, string]
assert must(toMsgPack(X(x: tab))) == @[0x81'u8, 161, 120, 0x81, 254, 161, 122]

when MsgWriter isnot StaticField:
  {.error: "expected static field support".}

func takeIndex(i: var int): RecordPosition =
  result = RecordPosition(i)
  inc i

func selectSlot(i: int; calls: var int): int =
  inc calls
  result = i

try:
  var outputs = [writer(), writer()]
  var i, calls = 0
  outputs[0].beginRecord(1)
  outputs[selectSlot(i, calls)].writeStaticField(takeIndex(i), "a")
  outputs[0].writeBool(true)
  outputs[0].endRecord()
  outputs[1].writeBool(false)
  let first = outputs[0].finishWrite()
  let second = outputs[1].finishWrite()
  assert calls == 1 and i == 1
  assert first == @[0x81'u8, 0xa1, 97, 0xc3]
  assert second == @[0xc2'u8]
except SerdeFailure as failure: panic diagnostic(failure).message

try:
  var s = writer()
  var i = 0
  const key = "a"
  s.beginRecord(2)
  s.writeStaticField(takeIndex(i), "é")
  assert i == 1
  s.writeBool(true)
  s.writeStaticField(takeIndex(i), key)
  assert i == 2
  s.writeBool(false)
  s.endRecord()
  assert s.finishWrite() == @[0x82'u8, 0xa2, 0xc3, 0xa9, 0xc3, 0xa1, 97, 0xc2]
except SerdeFailure as failure: panic diagnostic(failure).message

try:
  var s = writer()
  s.beginRecord(1)
  s.writeStaticField(RecordPosition(0), "\xff")
  panic "expected invalid field name"
except SerdeFailure as failure: assert diagnostic(failure).kind == invalidValue
