## Independent bytes for float, timestamp and 32-bit length boundaries.
import checkcalls, std/[assertions, strutils]
import sersir, sersir/wirebits, sersir_msgpack, sersir_msgpack/[reader, value]

proc checkTree(input: openArray[byte]) {.raises: SerdeFailure.} =
  var cursor = reader(input)
  cursor.skipValue()
  cursor.finishRead()
  let item = fromMsgPack(input, Value)
  assert toMsgPack(item) == input

proc checkTime(seconds: int64; nanos: uint32; input: openArray[byte]) {.raises: SerdeFailure.} =
  let stamp = fromMsgPack(input, Timestamp)
  assert stamp.seconds == seconds and stamp.nanoseconds == nanos
  assert toMsgPack(Timestamp(seconds: seconds, nanoseconds: nanos)) == input
  checkTree(input)

proc checkFloats() {.raises: SerdeFailure.} =
  for wire in [[0xca'u8, 0x7f, 0xc0, 0, 1], [0xca'u8, 0xff, 0x80, 0, 0], [0xca'u8, 0x80, 0, 0, 0]]:
    let x = fromMsgPack(wire, float32)
    assert toMsgPack(x) == wire
    checkTree(wire)
  for wire in [[0xcb'u8, 0x7f, 0xf8, 0, 0, 0, 0, 0, 1], [0xcb'u8, 0xff, 0xf0, 0, 0, 0, 0, 0, 0],
      [0xcb'u8, 0x80, 0, 0, 0, 0, 0, 0, 0]]:
    let x = fromMsgPack(wire, float64)
    assert toMsgPack(x) == wire
    checkTree(wire)
    let narrow = fromMsgPack(wire, float32)
    if wire[1] == 0x7f: assert narrow != narrow
    elif wire[1] == 0xff: assert narrow == NegInf
    else: assert floatBits(narrow) == 0x80000000'u32

  for sign in [0x47'u8, 0xc7]:
    # FLT_MAX as a double, then one double ULP further away from zero.
    var wire = [0xcb'u8, sign, 0xef, 255, 255, 0xe0, 0, 0, 0]
    let narrow = fromMsgPack(wire, float32)
    assert floatBits(narrow) == (if sign == 0x47: 0x7f7fffff'u32 else: 0xff7fffff'u32)
    wire[8] = 1
    assert rejected(fromMsgPack(wire, float32)).kind == outOfRange

proc checkLargePayloads() {.raises: SerdeFailure.} =
  const n = 65536
  let text = repeat("x", n)
  let data = newSeqOf[byte](n, 120)
  for marker in [0xdb'u8, 0xc6, 0xc9]:
    var wire = @[marker, 0'u8, 1, 0, 0]
    if marker == 0xc9: wire.add 7'u8
    for b in data: wire.add b
    case marker
    of 0xdb:
      assert toMsgPack(text) == wire
      assert fromMsgPack(wire, string) == text
    of 0xc6:
      assert toMsgPack(data) == wire
      assert fromMsgPack(wire, seq[byte]) == data
    else:
      assert toMsgPack(Extension(code: 7, data: data)) == wire
      let ext = fromMsgPack(wire, Extension)
      assert ext.code == 7 and ext.data == data
    checkTree(wire)

try:
  checkFloats()
  checkLargePayloads()
  checkTime(0, 0, [0xd6'u8, 255, 0, 0, 0, 0])
  checkTime(0xffffffff'i64, 0, [0xd6'u8, 255, 255, 255, 255, 255])
  checkTime(0, 1, [0xd7'u8, 255, 0, 0, 0, 4, 0, 0, 0, 0])
  checkTime(1'i64 shl 32, 0, [0xd7'u8, 255, 0, 0, 0, 1, 0, 0, 0, 0])
  checkTime((1'i64 shl 34) - 1, 999999999, [0xd7'u8, 255, 0xee, 0x6b, 0x27, 255, 255, 255, 255, 255])
  checkTime(1'i64 shl 34, 0, [0xc7'u8, 12, 255, 0, 0, 0, 0, 0, 0, 0, 4, 0, 0, 0, 0])
  checkTime(-1, 0, [0xc7'u8, 12, 255, 0, 0, 0, 0, 255, 255, 255, 255, 255, 255, 255, 255])
  checkTime(low(int64), 0, [0xc7'u8, 12, 255, 0, 0, 0, 0, 0x80, 0, 0, 0, 0, 0, 0, 0])
  checkTime(high(int64), 999999999, [0xc7'u8, 12, 255, 0x3b, 0x9a, 0xc9, 255, 0x7f, 255, 255, 255, 255, 255, 255, 255])

  let badNanos = [0xc7'u8, 12, 255, 0x3b, 0x9a, 0xca, 0, 0, 0, 0, 0, 0, 0, 0, 0]
  assert rejected(fromMsgPack(badNanos, Timestamp)).kind == invalidValue
  assert rejected(fromMsgPack(badNanos, Value)).kind == invalidValue
  try:
    var bad = reader(badNanos)
    bad.skipValue()
    panic "expected invalid timestamp"
  except SerdeFailure as failure: assert diagnostic(failure).kind == invalidValue

  let longer = [0xc7'u8, 4, 255, 0, 0, 0, 1]
  assert fromMsgPack(longer, Timestamp).seconds == 1
  assert toMsgPack(fromMsgPack(longer, Value)) == [0xd6'u8, 255, 0, 0, 0, 1]
  var d = reader(longer)
  d.skipValue()
  d.finishRead()
except SerdeFailure as failure: panic diagnostic(failure).message
