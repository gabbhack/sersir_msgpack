## S24 MessagePack KindReader + peekKind / peekMsgKind verification (A89):
## - Marker matrix: fixint, uint64, int64, float32, float64, str, bin, array, map, nil, bool, ext, 0xc1
## - Verify vkNumber does not erase mpSigned/mpUnsigned/mpFloat32/mpFloat64 for Value or skipValue
## - Verify ext does not masquerade as string or bytes
## - Verify post-skip boundaries, budgets, double-peek idempotence, and manual Recipient codec
import checkcalls
import std/assertions
import sersir
import sersir_msgpack
import sersir_msgpack/[reader, writer, value]

proc expectErr(e: SerdeError; kind: ErrorKind; path: string) =
  assert e.kind == kind, "expected " & $kind & " at '" & path & "', got " & $e.kind & " at '" & e.path & "': " &
    e.message
  assert e.path == path, "expected path '" & path & "', got '" & e.path & "' (" & $e.kind & ": " & e.message & ")"
  assert e.message.len > 0

# ---- Marker matrix: peekKind (ValueKind) vs peekMsgKind (MsgKind) ----
proc checkMarker(wire: openArray[byte]; expectedVal: ValueKind; expectedMsg: MsgKind) =
  var d = reader(wire)
  assert d.position == 0
  let k1 = must(d.peekKind())
  let k2 = must(d.peekKind())
  assert k1 == expectedVal and k2 == expectedVal
  assert must(d.peekMsgKind()) == expectedMsg
  assert d.position == 0

block markerMatrix:
  # Positive fixint, negative fixint, uint8/16/32/64, int8/16/32/64, float32, float64 -> all vkNumber
  checkMarker([0x00'u8], vkNumber, mpUnsigned)
  checkMarker([0x7f'u8], vkNumber, mpUnsigned)
  checkMarker([0xcc'u8, 200], vkNumber, mpUnsigned)
  checkMarker([0xcd'u8, 0x01, 0x00], vkNumber, mpUnsigned)
  checkMarker([0xce'u8, 0, 1, 0, 0], vkNumber, mpUnsigned)
  checkMarker([0xcf'u8, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff], vkNumber, mpUnsigned)

  checkMarker([0xe0'u8], vkNumber, mpSigned)
  checkMarker([0xff'u8], vkNumber, mpSigned)
  checkMarker([0xd0'u8, 0x80], vkNumber, mpSigned)
  checkMarker([0xd1'u8, 0x80, 0x00], vkNumber, mpSigned)
  checkMarker([0xd2'u8, 0x80, 0, 0, 0], vkNumber, mpSigned)
  checkMarker([0xd3'u8, 0x80, 0, 0, 0, 0, 0, 0, 0], vkNumber, mpSigned)

  checkMarker([0xca'u8, 0x3e, 0x00, 0x00, 0x00], vkNumber, mpFloat32) # 0.125'f32
  checkMarker([0xcb'u8, 0xbf, 0xe0, 0, 0, 0, 0, 0, 0], vkNumber, mpFloat64) # -0.5'f64

  # Nil, bool
  checkMarker([0xc0'u8], vkNull, mpNil)
  checkMarker([0xc2'u8], vkBool, mpBool)
  checkMarker([0xc3'u8], vkBool, mpBool)

  # String (fixstr, str8, str16, str32)
  checkMarker([0xa0'u8], vkString, mpString)
  checkMarker([0xa2'u8, 104, 105], vkString, mpString)
  checkMarker([0xd9'u8, 1, 97], vkString, mpString)
  checkMarker([0xda'u8, 0, 1, 97], vkString, mpString)
  checkMarker([0xdb'u8, 0, 0, 0, 1, 97], vkString, mpString)

  # Binary (bin8, bin16, bin32) -> vkBytes (never vkString)
  checkMarker([0xc4'u8, 1, 0xff], vkBytes, mpBinary)
  checkMarker([0xc5'u8, 0, 1, 0xff], vkBytes, mpBinary)
  checkMarker([0xc6'u8, 0, 0, 0, 1, 0xff], vkBytes, mpBinary)

  # Array (fixarray, array16, array32)
  checkMarker([0x90'u8], vkArray, mpArray)
  checkMarker([0xdc'u8, 0, 0], vkArray, mpArray)
  checkMarker([0xdd'u8, 0, 0, 0, 0], vkArray, mpArray)

  # Map (fixmap, map16, map32)
  checkMarker([0x80'u8], vkObject, mpMap)
  checkMarker([0xde'u8, 0, 0], vkObject, mpMap)
  checkMarker([0xdf'u8, 0, 0, 0, 0], vkObject, mpMap)

  # Extensions (fixext1..16, ext8..32, timestamp ext -1) -> vkExtension (never vkString or vkBytes)
  checkMarker([0xd4'u8, 7, 0xaa], vkExtension, mpExt)
  checkMarker([0xd5'u8, 7, 1, 2], vkExtension, mpExt)
  checkMarker([0xd6'u8, 0xff, 0, 0, 0, 1], vkExtension, mpExt) # timestamp32
  checkMarker([0xd7'u8, 7, 1, 2, 3, 4, 5, 6, 7, 8], vkExtension, mpExt)
  checkMarker([0xc7'u8, 2, 7, 1, 2], vkExtension, mpExt)
  checkMarker([0xc8'u8, 0, 1, 7, 9], vkExtension, mpExt)
  checkMarker([0xc9'u8, 0, 0, 0, 1, 7, 9], vkExtension, mpExt)

  # Reserved 0xc1 -> invalidSyntax, position unchanged
  var bad = reader([0xc1'u8])
  expectErr(rejected(bad.peekKind()), invalidSyntax, "")
  expectErr(rejected(bad.peekMsgKind()), invalidSyntax, "")
  assert bad.position == 0

  # EOF -> invalidSyntax, position unchanged
  let empty: seq[byte] = @[]
  var eofReader = reader(empty)
  expectErr(rejected(eofReader.peekKind()), invalidSyntax, "")
  expectErr(rejected(eofReader.peekMsgKind()), invalidSyntax, "")
  assert eofReader.position == 0

# ---- Dynamic Value precision preservation (signed/unsigned/float32/float64/ext/bin) ----
block dynamicValuePreserved:
  let original = ArrayValue(items: @[
    IntValue(signed: low(int64)),
    IntValue(signed: -1),
    UIntValue(unsigned: 0'u64),
    UIntValue(unsigned: high(uint64)),
    Float32Value(single: 0.125'f32),
    Float64Value(double: -0.5'f64),
    StringValue(text: "abc"),
    BinaryValue(data: @[0'u8, 0xc1, 0xff]),
    ExtValue(extension: Extension(code: 9, data: @[1'u8, 2, 3])),
    TimeValue(timestamp: Timestamp(seconds: -30, nanoseconds: 500)),
    NilValue(),
    BoolValue(flag: true)
  ])
  let wire = must(toMsgPack(original))
  var d = reader(wire)
  assert must(d.peekKind()) == vkArray and must(d.peekMsgKind()) == mpArray
  assert d.position == 0
  let decoded = must(deserialize(d, Value))
  must(d.finishRead())
  assert must(toMsgPack(decoded)) == wire
  case decoded
  of ArrayValue(items):
    assert items.len == 12
    case items[0]
    of IntValue(v): assert v == low(int64)
    else: assert false
    case items[3]
    of UIntValue(v): assert v == high(uint64)
    else: assert false
    case items[4]
    of Float32Value(v): assert v == 0.125'f32
    else: assert false
    case items[5]
    of Float64Value(v): assert v == -0.5'f64
    else: assert false
    case items[7]
    of BinaryValue(b): assert b == @[0'u8, 0xc1, 0xff]
    else: assert false
    case items[8]
    of ExtValue(ext): assert ext.code == 9 and ext.data == @[1'u8, 2, 3]
    else: assert false
    case items[9]
    of TimeValue(ts): assert ts.seconds == -30 and ts.nanoseconds == 500
    else: assert false
  else: assert false

# ---- Post-skip boundary check across all numeric/bin/ext/container markers ----
block postSkipBoundaries:
  # Concatenated values: low(int64), high(uint64), float32, float64, bin, ext, timestamp, nested array, sentinel "end"
  let off1 = must(toMsgPack(low(int64)))
  var streamBytes: seq[byte] = @[]
  var offsets: seq[int] = @[0]
  var expectedKinds: seq[ValueKind] = @[]

  proc appendChunk(buf: var seq[byte]; offs: var seq[int]; kinds: var seq[ValueKind];
      chunk: seq[byte]; k: ValueKind) =
    for b in chunk: buf.add b
    offs.add buf.len
    kinds.add k

  appendChunk(streamBytes, offsets, expectedKinds, off1, vkNumber)
  appendChunk(streamBytes, offsets, expectedKinds, must(toMsgPack(high(uint64))), vkNumber)
  appendChunk(streamBytes, offsets, expectedKinds, must(toMsgPack(0.125'f32)), vkNumber)
  appendChunk(streamBytes, offsets, expectedKinds, must(toMsgPack(-0.5'f64)), vkNumber)
  appendChunk(streamBytes, offsets, expectedKinds, must(toMsgPack(@[1'u8, 0xc1, 2])), vkBytes)
  appendChunk(streamBytes, offsets, expectedKinds, must(toMsgPack(Extension(code: 5, data: @[9'u8, 8]))), vkExtension)
  appendChunk(streamBytes, offsets, expectedKinds, must(toMsgPack(Timestamp(seconds: 100, nanoseconds: 7))),
    vkExtension)
  appendChunk(streamBytes, offsets, expectedKinds, must(toMsgPack(@[1, 2, 3])), vkArray)
  let sentinelOffset = streamBytes.len
  for b in must(toMsgPack("end")): streamBytes.add b

  var d = reader(streamBytes)
  for i in 0 ..< expectedKinds.len:
    assert d.position == offsets[i]
    assert must(d.peekKind()) == expectedKinds[i]
    assert must(d.peekKind()) == expectedKinds[i]
    assert d.position == offsets[i]
    must(d.skipValue())
    assert d.position == offsets[i + 1]

  assert d.position == sentinelOffset
  assert must(d.peekKind()) == vkString
  assert must(deserialize(d, string)) == "end"
  must(d.finishRead())

# ---- Manual D: KindReader Recipient codec + budget equivalence ----
type
  Recipient = object
    case
    of ChatNumber: number: int64
    of Channel: username: string

  Target {.serde.} = object
    chat_id: Recipient

proc deserialize*[D: KindReader](d: var D; t: typedesc[Recipient]): Recipient {.raises: SerdeFailure.} =
  let first = d.peekKind()
  let second = d.peekKind()
  assert first == second
  case first
  of vkNumber:
    result = Recipient.ChatNumber(number: deserialize(d, int64))
  of vkString:
    result = Recipient.Channel(username: deserialize(d, string))
  else:
    reject(wrongType, "expected chat ID or username")

block recipientAndBudgets:
  # Number and string at root and nested
  let numWire = must(toMsgPack(-1009876543210'i64))
  let rNum = must(fromMsgPack(numWire, Recipient, DecodeLimits(maxInputBytes: numWire.len)))
  case rNum
  of ChatNumber(n): assert n == -1009876543210'i64
  else: assert false

  let strWire = must(toMsgPack("@news"))
  let rStr = must(fromMsgPack(strWire, Recipient, DecodeLimits(maxStringBytes: 5, maxInputBytes: strWire.len)))
  case rStr
  of Channel(u): assert u == "@news"
  else: assert false

  # Float peeks as vkNumber -> readInt rejects with wrongType (never retries string)
  expectErr(rejected(fromMsgPack([0xcb'u8, 0x3f, 0xf8, 0, 0, 0, 0, 0, 0], Recipient)), wrongType, "")
  # high(uint64) peeks as vkNumber -> readInt rejects with outOfRange
  expectErr(rejected(fromMsgPack([0xcf'u8, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff], Recipient)),
    outOfRange, "")
  # bool, nil, map, array, bin, ext -> wrongType
  for bad in [@[0xc3'u8], @[0xc0'u8], @[0x80'u8], @[0x90'u8], @[0xc4'u8, 1, 9], @[0xd4'u8, 7, 1]]:
    expectErr(rejected(fromMsgPack(bad, Recipient)), wrongType, "")
  # 0xc1 -> invalidSyntax
  expectErr(rejected(fromMsgPack([0xc1'u8], Recipient)), invalidSyntax, "")

  # Nested path /chat_id
  let nestedReserved = @[0x81'u8, 0xa7, byte('c'), byte('h'), byte('a'), byte('t'), byte('_'), byte('i'), byte('d'),
    0xc1]
  expectErr(rejected(fromMsgPack(nestedReserved, Target)), invalidSyntax, "/chat_id")

  let nestedExt = @[0x81'u8, 0xa7, byte('c'), byte('h'), byte('a'), byte('t'), byte('_'), byte('i'), byte('d'),
    0xd4, 7, 1]
  expectErr(rejected(fromMsgPack(nestedExt, Target)), wrongType, "/chat_id")
