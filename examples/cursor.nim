import std/[assertions, syncio]
import sersir, sersir_msgpack/reader

# Three consecutive messages carry a channel, an optional details map and a status.
let input = [7'u8, 0x81, 0xa2, 105, 100, 42, 0xc3]
try:
  var cursor = reader(input, DecodeLimits(maxInputBytes: 64, maxTotalItems: 8))
  let channel = deserialize(cursor, uint16)
  if cursor.peekMsgKind() == mpMap:
    cursor.skipValue()
  let online = deserialize(cursor, bool)
  cursor.finishRead()
  assert channel == 7 and online and cursor.position == input.len
  echo "Channel ", channel, " is online"
except SerdeFailure as failure:
  panic diagnostic(failure).message
