import std/[assertions, result, opt]
import sersir
import sersir_msgpack
import sersir_msgpack/[value, wire, reader]

template fails(bytes, typ, expected: untyped) {.untyped.} =
  case fromMsgPack(bytes, typ)
  of Ok(_): assert false, "expected rejection"
  of Err(e): assert e.kind == expected, e.message

let empty: seq[byte] = @[]
fails(empty, Value, invalidSyntax)
fails([0xc1'u8], Value, invalidSyntax)
fails([0xc0'u8, 0], Value, trailingData)
fails([0xa1'u8, 0xff], string, invalidSyntax)
fails([0xa3'u8, 0xed, 0xa0, 0x80], Value, invalidSyntax)
fails([0xa0'u8], seq[byte], wrongType)
fails([0xc4'u8, 0], string, wrongType)
fails([0x90'u8], seq[byte], wrongType)
fails([0x80'u8], seq[int], wrongType)
fails([0xc3'u8], int, wrongType)
fails([1'u8], bool, wrongType)
fails([0xff'u8], uint, outOfRange)
fails([0xcf'u8, 128, 0, 0, 0, 0, 0, 0, 0], int64, outOfRange)
fails([0xcc'u8, 128], int8, outOfRange)
fails([0xcd'u8, 1, 0], uint8, outOfRange)
fails([0xcb'u8, 0x7f, 0xef, 255, 255, 255, 255, 255, 255], float32, outOfRange)
fails([0xd4'u8, 0xff, 0], Value, invalidValue)
fails([0xd7'u8, 0xff, 0xee, 0x6b, 0x28, 0, 0, 0, 0, 0], Timestamp, invalidValue)
fails([0xd6'u8, 0xff, 0, 0, 0, 1], Extension, wrongType)
fails([0xd6'u8, 0, 0, 0, 0, 1], Timestamp, wrongType)
for lead in [0xc6'u8, 0xc9, 0xdb, 0xdd, 0xdf]:
  let huge = [lead, 0xff'u8, 255, 255, 255, 0]
  fails(huge, Value, invalidSyntax)
assert toMsgPack("\xc0\x80").error(default(SerdeError)).kind == invalidValue
assert toMsgPack(Timestamp(nanoseconds: 1000000000)).error(default(SerdeError)).kind == invalidValue
assert toMsgPack(Extension(code: -1)).error(default(SerdeError)).kind == invalidValue
assert toMsgPack(some(none[int]())).error(default(SerdeError)).kind == unsupportedValue
assert toMsgPack(some(NilValue())).error(default(SerdeError)).kind == unsupportedValue
assert toMsgPack(none[int]()).get(@[]) == @[0xc0'u8]
assert fromMsgPack([0xc0'u8], Opt[string]).get(some("bad")).isNone
assert fromMsgPack([0xd1'u8, 0, 128], uint8).get(0'u8) == 128
assert fromMsgPack([0xcc'u8, 127], int8).get(0'i8) == 127
assert fromMsgPack([0xca'u8, 0x7f, 128, 0, 0], float64).get(0.0) == Inf
assert fromMsgPack(toMsgPack(low(int64)).get(@[]), int64).get(0'i64) == low(int64)
assert fromMsgPack(toMsgPack(high(uint64)).get(@[]), uint64).get(0'u64) == high(uint64)

# Force every prefix to fail, including truncation after a complete child.
let message = toMsgPack((@[0xc1'u8], @["α", "β"], 1.5, 1.25'f32, -32769, high(uint64),
    Timestamp(seconds: -1), Extension(code: 0, data: @[1'u8, 2, 3]))).get(@[])
assert message.len > 0 and fromMsgPack(message, Value).isOk
for i in 0 ..< message.len:
  let prefix = message.toOpenArray(0, i-1)
  fails(prefix, Value, invalidSyntax)

proc skip(bytes: openArray[byte]): bool =
  var d = reader(bytes)
  try:
    d.skipValue()
    d.finishRead()
    result = true
  except SerdeFailure: result = false

# Dynamic and skipped containers must share a depth limit. The limit is inclusive.
var nested: seq[byte] = @[]
for i in 0 ..< MaxDepth: nested.add 0x91'u8
nested.add 0x90'u8
assert not skip(nested)
fails(nested, Value, outOfRange)
nested[MaxDepth] = 0xc0
assert skip(nested)
case fromMsgPack(nested, Value)
of Ok(root):
  assert toMsgPack(root).get(@[]) == nested
  assert toMsgPack(ArrayValue(items: @[root])).error(default(SerdeError)).kind == outOfRange
of Err(e): assert false, e.message

# Check that a skipped marker follows the same syntax rules as a decoded one.
for lead in 0 .. 255:
  var payload = newSeq[byte](36)
  payload[0] = byte(lead)
  for n in 1 .. payload.len:
    let input = payload.toOpenArray(0, n-1)
    assert skip(input) == fromMsgPack(input, Value).isOk
