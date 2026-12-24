## Keep both cursors live before reading: a template-local temporary would
## be gone (or overwritten by the second constructor) at the first access.
import std/assertions
import sersir, sersir_msgpack/reader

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

try: check()
except SerdeFailure as failure: panic diagnostic(failure).message
