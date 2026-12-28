import std/[assertions, syncio]
import sersir, sersir_msgpack/[reader, writer]

type Details {.serde.} = object
  room: string

try:
  # Each device sends a name, an optional details map and an online flag.
  var sender = writer()
  serialize(sender, "probe-7")
  serialize(sender, Details(room: "Lobby"))
  serialize(sender, true)
  let input = sender.finishWrite()

  var cursor = reader(input, DecodeLimits(maxInputBytes: 128, maxTotalItems: 8))
  let device = deserialize(cursor, string)
  if cursor.peekMsgKind() == mpMap:
    cursor.skipValue()
  let online = deserialize(cursor, bool)
  cursor.finishRead()
  assert cursor.position == input.len
  if online:
    echo device, " is online"
except SerdeFailure as failure:
  panic diagnostic(failure).message
