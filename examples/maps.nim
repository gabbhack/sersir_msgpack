import std/[assertions, syncio, tables]
import sersir, sersir/maps, sersir_msgpack, sersir_msgpack/value

# Two sensors claim the same channel. A map of pairs can represent both.
let channel = UIntValue(unsigned: 7)
let labels = MapValue(pairs: @[
  (channel, StringValue(text: "Lobby")),
  (channel, StringValue(text: "Roof"))
])

try:
  let input = toMsgPack(labels)
  try:
    discard fromMsgPack(input, Table[uint16, string])
    panic "expected a duplicate key"
  except SerdeFailure as failure:
    let err = diagnostic(failure)
    assert err.kind == duplicateField and err.path == "/1/key"
    echo "Duplicate channel at ", err.path

  # Recover the original entries in order for a conflict report.
  case fromMsgPack(input, Value)
  of MapValue(entries):
    assert entries.len == 2
    for pair in entries:
      case pair[1]
      of StringValue(label): echo label
      else: panic "expected a sensor label"
  else: panic "expected a map"
except SerdeFailure as failure:
  panic diagnostic(failure).message
