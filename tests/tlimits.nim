import checkcalls
import std/[assertions, opt]
import sersir
import sersir_msgpack
import sersir_msgpack/[value, wire, reader]

template fails(bytes, typ, expected: untyped) {.untyped.} =
  let e = rejected(fromMsgPack(bytes, typ))
  assert e.kind == expected, e.message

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
assert rejected(toMsgPack("\xc0\x80")).kind == invalidValue
assert rejected(toMsgPack(Timestamp(nanoseconds: 1000000000))).kind == invalidValue
assert rejected(toMsgPack(Extension(code: -1))).kind == invalidValue
assert rejected(toMsgPack(some(none[int]()))).kind == unsupportedValue
assert rejected(toMsgPack(some(NilValue()))).kind == unsupportedValue
assert must(toMsgPack(none[int]())) == @[0xc0'u8]
assert must(fromMsgPack([0xc0'u8], Opt[string])).isNone
assert must(fromMsgPack([0xd1'u8, 0, 128], uint8)) == 128
assert must(fromMsgPack([0xcc'u8, 127], int8)) == 127
assert must(fromMsgPack([0xca'u8, 0x7f, 128, 0, 0], float64)) == Inf
assert must(fromMsgPack(must(toMsgPack(low(int64))), int64)) == low(int64)
assert must(fromMsgPack(must(toMsgPack(high(uint64))), uint64)) == high(uint64)

# Force every prefix to fail, including truncation after a complete child.
let message = must(toMsgPack((@[0xc1'u8], @["α", "β"], 1.5, 1.25'f32, -32769, high(uint64),
    Timestamp(seconds: -1), Extension(code: 0, data: @[1'u8, 2, 3]))))
assert message.len > 0
discard must(fromMsgPack(message, Value))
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
let aboveCap = DecodeLimits(maxDepth: MaxDepth + 1)
assert rejected(fromMsgPack(nested, Value, aboveCap)).kind == outOfRange
let scalarOnly = DecodeLimits(maxDepth: 0)
assert must(fromMsgPack([0'u8], int, scalarOnly)) == 0
assert rejected(fromMsgPack([0x90'u8], seq[int], scalarOnly)).kind == outOfRange
assert rejected(fromMsgPack([0xc1'u8], seq[int], scalarOnly)).kind == invalidSyntax
assert rejected(fromMsgPack([0x80'u8], seq[int], scalarOnly)).kind == wrongType
nested[MaxDepth] = 0xc0
assert skip(nested)
try:
  let root = fromMsgPack(nested, Value)
  assert must(toMsgPack(root)) == nested
  assert rejected(toMsgPack(ArrayValue(items: @[root]))).kind == outOfRange
except SerdeFailure as failure: panic diagnostic(failure).message

# Check that a skipped marker follows the same syntax rules as a decoded one.
for lead in 0 .. 255:
  var payload = newSeq[byte](36)
  payload[0] = byte(lead)
  for n in 1 .. payload.len:
    let input = payload.toOpenArray(0, n-1)
    try:
      discard fromMsgPack(input, Value)
      assert skip(input)
    except SerdeFailure: assert not skip(input)

# Flip each bit of a compound message. Skipping and building a tree must
# agree on acceptance. Successful decodes must stabilize after one encoding.
var mutated = message
for i in 0 ..< message.len:
  for bit in 0 .. 7:
    mutated[i] = message[i] xor byte(1 shl bit)
    try:
      let tree = fromMsgPack(mutated, Value)
      assert skip(mutated)
      let canonical = must(toMsgPack(tree))
      let decoded = must(fromMsgPack(canonical, Value))
      assert must(toMsgPack(decoded)) == canonical
    except SerdeFailure:
      assert not skip(mutated)
  mutated[i] = message[i]
