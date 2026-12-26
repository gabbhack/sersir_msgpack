## S14 / A39 MessagePack boundary tests: exact length boundary, 1-byte truncation,
## budget exhaustion, and borrowed slice lifetime preservation.
import std/[assertions, tables]
import sersir, sersir/[binary, maps], sersir_msgpack

template expectErr(body: untyped; expectedKind: ErrorKind; expectedPath, expectedMsg: string) =
  var failed = false
  try:
    discard body
  except SerdeFailure as e:
    let d = diagnostic(e)
    assert d.kind == expectedKind, "kind=" & $d.kind & " msg=" & d.message
    assert d.path == expectedPath, "path=" & d.path
    assert d.message == expectedMsg, "msg=" & d.message
    failed = true
  assert failed, "expected error: " & expectedMsg

type
  BorrowedPair {.serde.} = object
    text: TextSpan
    raw: ByteSpan

# 1. Exact boundary: owned & borrowed bytes/strings/ext/containers.
try:
  let binExact = [0xc4'u8, 4, 1, 2, 3, 4]
  assert fromMsgPack(binExact, seq[byte], DecodeLimits(maxBinaryBytes: 4)) == @[1'u8, 2, 3, 4]
  let binDoc = fromMsgPackBorrowed(binExact, ByteSpan, DecodeLimits(maxBinaryBytes: 4))
  assert binDoc[binDoc.value] == [1'u8, 2, 3, 4]

  let strExact = [0xa4'u8, byte('a'), byte('b'), byte('c'), byte('d')]
  assert fromMsgPack(strExact, string, DecodeLimits(maxStringBytes: 4)) == "abcd"
  let strDoc = fromMsgPackBorrowed(strExact, TextSpan, DecodeLimits(maxStringBytes: 4))
  assert strDoc[strDoc.value] == ['a', 'b', 'c', 'd']

  let emptyBin = [0xc4'u8, 0]
  assert fromMsgPack(emptyBin, seq[byte], DecodeLimits(maxBinaryBytes: 0)).len == 0
  let emptyDoc = fromMsgPackBorrowed(emptyBin, ByteSpan, DecodeLimits(maxBinaryBytes: 0))
  assert emptyDoc[emptyDoc.value].len == 0

  let extExact = [0xc7'u8, 3, 7, 10, 20, 30]
  let ext = fromMsgPack(extExact, Extension, DecodeLimits(maxBinaryBytes: 3))
  assert ext.code == 7 and ext.data == @[10'u8, 20, 30]

  # Borrowed record with both TextSpan and ByteSpan at exact length boundary.
  let pairWire = [
    0x82'u8,
    0xa4, byte('t'), byte('e'), byte('x'), byte('t'), 0xa2, byte('o'), byte('k'),
    0xa3, byte('r'), byte('a'), byte('w'), 0xc4, 2, 0xaa, 0xbb,
  ]
  let pairDoc = fromMsgPackBorrowed(pairWire, BorrowedPair, DecodeLimits(maxInputBytes: pairWire.len))
  assert pairDoc[pairDoc.value.text] == ['o', 'k']
  assert pairDoc[pairDoc.value.raw] == [0xaa'u8, 0xbb]

  # Exact container item & total-item boundaries.
  let arrExact = [0x93'u8, 1, 2, 3]
  assert fromMsgPack(arrExact, seq[int], DecodeLimits(maxItems: 3, maxTotalItems: 3)) == @[1, 2, 3]
  let mapExact = [0x82'u8, 0xa1, byte('a'), 1, 0xa1, byte('b'), 2]
  let tab = fromMsgPack(mapExact, Table[string, int], DecodeLimits(maxItems: 2, maxTotalItems: 2))
  assert tab.getOrDefault("a") == 1 and tab.getOrDefault("b") == 2
except SerdeFailure as e:
  panic diagnostic(e).message

# 2. Truncation by 1 byte on every binary/text/ext/container boundary.
expectErr(fromMsgPack([0xc4'u8, 4, 1, 2, 3], seq[byte]), invalidSyntax, "", "range outside input")
expectErr(fromMsgPackBorrowed([0xc4'u8, 4, 1, 2, 3], ByteSpan), invalidSyntax, "", "range outside input")
expectErr(fromMsgPack([0xa4'u8, byte('a'), byte('b'), byte('c')], string), invalidSyntax, "", "range outside input")
expectErr(fromMsgPackBorrowed([0xa4'u8, byte('a'), byte('b'), byte('c')], TextSpan), invalidSyntax, "", "range outside input")
expectErr(fromMsgPack([0xc7'u8, 3, 7, 10, 20], Extension), invalidSyntax, "", "truncated extension")
expectErr(fromMsgPack([0x93'u8, 1, 2], seq[int]), invalidSyntax, "", "truncated container")
expectErr(fromMsgPack([0x82'u8, 0xa1, byte('a'), 1], Table[string, int]), invalidSyntax, "", "truncated container")
expectErr(fromMsgPack([0xc4'u8], seq[byte]), invalidSyntax, "", "truncated number")
expectErr(fromMsgPack(newSeq[byte](0), int), invalidSyntax, "", "truncated MessagePack")

# 3. Invalid UTF-8 at exact boundary.
expectErr(fromMsgPack([0xa2'u8, byte('a'), 0xff'u8], string), invalidSyntax, "", "invalid UTF-8")
expectErr(fromMsgPackBorrowed([0xa2'u8, byte('a'), 0xff'u8], TextSpan), invalidSyntax, "", "invalid UTF-8")

# 4. Budget exhaustion preserves exact outOfRange diagnostics.
expectErr(fromMsgPack([0xc4'u8, 4, 1, 2, 3, 4], seq[byte], DecodeLimits(maxInputBytes: 5)),
    outOfRange, "", "input byte limit exceeded")
expectErr(fromMsgPack([0xc4'u8, 4, 1, 2, 3, 4], seq[byte], DecodeLimits(maxBinaryBytes: 3)),
    outOfRange, "", "binary byte limit exceeded")
expectErr(fromMsgPack([0xa4'u8, byte('a'), byte('b'), byte('c'), byte('d')], string, DecodeLimits(maxStringBytes: 3)),
    outOfRange, "", "string byte limit exceeded")
expectErr(fromMsgPack([0xc7'u8, 3, 7, 10, 20, 30], Extension, DecodeLimits(maxBinaryBytes: 2)),
    outOfRange, "", "extension byte limit exceeded")
expectErr(fromMsgPack([0x93'u8, 1, 2, 3], seq[int], DecodeLimits(maxItems: 2)),
    outOfRange, "", "container item limit exceeded")
expectErr(fromMsgPack([0x92'u8, 0x92, 1, 2, 0x92, 3, 4], seq[seq[int]], DecodeLimits(maxTotalItems: 5)),
    outOfRange, "/1", "container item limit exceeded")
expectErr(fromMsgPack([0x91'u8, 0x91, 1], seq[seq[int]], DecodeLimits(maxDepth: 1)),
    outOfRange, "/0", "container depth exceeded")
