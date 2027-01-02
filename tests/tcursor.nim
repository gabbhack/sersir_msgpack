## Keep both cursors live before reading: a template-local temporary would
## be gone (or overwritten by the second constructor) at the first access.
import std/assertions
import sersir, sersir/keys, sersir_msgpack/[reader, writer]

func makeBytes(): seq[byte] = @[4'u8]

proc check() {.raises: SerdeFailure.} =
  var first = reader([1'u8], DefaultDecodeLimits)
  var second = reader([2'u8], DefaultDecodeLimits)
  var literal = reader(@[3'u8])
  var returned = reader(makeBytes())
  var limited = reader(makeBytes(), DecodeLimits(maxInputBytes: 1))
  assert first.readUInt() == 1
  assert second.readUInt() == 2
  assert literal.readUInt() == 3
  assert returned.readUInt() == 4
  assert limited.readUInt() == 4

  var ended = reader([0x80'u8, 42])
  ended.openRecord()
  case ended.nextField(RecordPosition(1), 0)
  of NameEnd(): discard
  else: assert false
  case ended.nextMatchedField(RecordPosition(1), EmptyNames, spellingHint(-1), EmptyPlan, true)
  of MatchEnd(): discard
  else: assert false
  ended.closeRecord()
  assert ended.readUInt() == 42

  # A manually supplied hint must not bypass normal string validation.
  var invalid = reader([0x81'u8, 0xa1, 0xff, 42])
  invalid.openRecord()
  try:
    discard invalid.nextMatchedField(RecordPosition(0), ["\xff"], spellingHint(0), EmptyPlan, false)
    assert false
  except SerdeFailure as failure:
    assert diagnostic(failure).kind == invalidSyntax

try: check()
except SerdeFailure as failure: panic diagnostic(failure).message

template invalidCursor(body: untyped) =
  try:
    body
    panic "expected invalid cursor operation"
  except SerdeFailure as failure:
    assert diagnostic(failure).kind == invalidValue

invalidCursor:
  var d = reader([0x90'u8])
  let n = d.openSeq()
  discard d.nextElement(ElementPosition(-1), n)
invalidCursor:
  var d = reader([0x80'u8])
  let n = d.openMap()
  discard d.nextKey(PairPosition(-1), n)
invalidCursor:
  var d = reader([0x80'u8])
  d.openRecord()
  discard d.nextField(RecordPosition(-1), 0)
invalidCursor:
  var d = reader([0x80'u8])
  d.openRecord()
  discard d.nextMatchedField(RecordPosition(-1), EmptyNames, spellingHint(-1), EmptyPlan, true)

# A record count cannot survive reuse of its stack slot by an array or a map.
proc readRecord(d: var MsgReader) {.raises: SerdeFailure.} =
  d.openRecord()
  discard d.nextField(RecordPosition(0), 0)
  d.skipValue()
  d.closeRecord()

invalidCursor:
  var d = reader([0x81'u8, 0xa0, 0, 0x91, 0xa0])
  d.readRecord()
  discard d.openSeq()
  discard d.nextField(RecordPosition(0), 0)
invalidCursor:
  var d = reader([0x81'u8, 0xa0, 0, 0x81, 0xa0, 0])
  d.readRecord()
  discard d.openMap()
  discard d.nextMatchedField(RecordPosition(0), EmptyNames, spellingHint(-1), EmptyPlan, true)

invalidCursor:
  var d = reader([0'u8])
  d.closeSeq()
invalidCursor:
  var d = reader([0'u8])
  d.closeMap()
invalidCursor:
  var d = reader([0'u8])
  d.closeRecord()
invalidCursor:
  var s = writer()
  s.endSeq()
invalidCursor:
  var s = writer()
  s.endMap()
invalidCursor:
  var s = writer()
  s.endRecord()
invalidCursor:
  var s = writer()
  s.beginSeq(-1)
