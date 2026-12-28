## Keep both cursors live before reading: a template-local temporary would
## be gone (or overwritten by the second constructor) at the first access.
import std/assertions
import sersir, sersir/keys, sersir_msgpack/reader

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
