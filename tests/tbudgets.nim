## Limits cover every entry point, including unknown values, keys and spans.
import checkcalls, std/assertions
import sersir, sersir_msgpack, sersir_msgpack/[reader, value]

template limited(call: untyped; expected = "") {.untyped.} =
  block:
    let e = rejected(call)
    assert e.kind == outOfRange and e.path == expected and e.message.len > 0

type Row {.serde.} = object
  x: string
let wire = [0x82'u8, 0xa1, 120, 0xa2, 0xc3, 0xa9, 0xa1, 121, 0x92, 0xc4, 2, 1, 2, 0]
let exact = DecodeLimits(maxDepth: 2, maxItems: 2, maxTotalItems: 4, maxStringBytes: 2,
    maxBinaryBytes: 2, maxInputBytes: wire.len)
assert must(fromMsgPack(wire, Row, exact)).x == "é"
discard must(fromMsgPack(wire, Value, exact))
limited(fromMsgPack(wire, Row, DecodeLimits(maxInputBytes: wire.len - 1)))
limited(fromMsgPack(wire, Row, DecodeLimits(maxItems: 1)))
limited(fromMsgPack(wire, Row, DecodeLimits(maxTotalItems: 3)), "/y")
limited(fromMsgPack(wire, Row, DecodeLimits(maxDepth: 1)), "/y")
limited(fromMsgPack(wire, Row, DecodeLimits(maxBinaryBytes: 1)), "/y")
limited(fromMsgPack(wire, Row, DecodeLimits(maxStringBytes: 1)), "/x")
limited(fromMsgPack(wire, Row, DecodeLimits(maxStringBytes: 0)))
limited(fromMsgPack(wire, Value, DecodeLimits(maxBinaryBytes: 1)), "/1/value/0")
assert rejected(fromMsgPack([0'u8], int, DecodeLimits(maxItems: -1))).kind == invalidValue

# The one-shot cursors check the entire input before decoding the first marker.
let reserved = [0xc1'u8]
let tooShort = DecodeLimits(maxInputBytes: 0)
limited(fromMsgPack(reserved, int, tooShort))
limited(fromMsgPackBorrowed(reserved, TextSpan, tooShort))
assert rejected(fromMsgPackBorrowed(reserved, TextSpan, DecodeLimits(maxItems: -1))).kind == invalidValue

let one = DecodeLimits(maxBinaryBytes: 1, maxStringBytes: 1)
limited(fromMsgPackBorrowed([0xc4'u8, 2, 0, 0], ByteSpan, one))
limited(fromMsgPackBorrowed([0xa2'u8, 97, 98], TextSpan, one))
limited(fromMsgPack([0xd5'u8, 1, 1, 2], Extension, one))
limited(fromMsgPack([0xd6'u8, 255, 0, 0, 0, 0], Timestamp, one))
limited(fromMsgPack([0xc6'u8, 255, 255, 255, 255], Value, one))
limited(fromMsgPack([0xdd'u8, 255, 255, 255, 255], seq[int], exact))
let zero = DecodeLimits(maxItems: 0, maxStringBytes: 0, maxBinaryBytes: 0, maxTotalItems: 0)
assert must(fromMsgPack([0x90'u8], seq[int], zero)).len == 0
assert must(fromMsgPack([0xa0'u8], string, zero)).len == 0
assert must(fromMsgPack([0xc4'u8, 0], seq[byte], zero)).len == 0
try:
  let frames = [0x91'u8, 0, 0x91, 1]
  var d = reader(frames, DecodeLimits(maxTotalItems: 1))
  d.skipValue()
  assert d.position == 2
  d.skipValue()
  panic "expected limit failure"
except SerdeFailure as failure: assert diagnostic(failure).kind == outOfRange

# A failure after a successful managed child must release it exactly once.
type
  Resource = object
    id: int
  Lease = ref Resource
var released = 0
func `=wasMoved`(x: var Resource) {.nodestroy, inline.} = zeroMem(addr x, sizeof(x))
proc `=destroy`(x: Resource) {.sideEffect.} = released += x.id
proc deserialize*[D: Deserializer](d: var D; t: typedesc[Lease]): Lease {.untyped, raises: SerdeFailure.} =
  result = Lease(id: d.readString().len)
limited(fromMsgPack([0x92'u8, 0xa1, 97, 0xa2, 97, 98], seq[Lease], one), "/1")
when defined(gcOrc) or defined(gcYrc): GC_fullCollect()
assert released == 1
{.feature: "assumeSync".}
