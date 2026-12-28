import std/[assertions, syncio]
import sersir, sersir_msgpack

type Reading {.serde.} = object
  channel: uint16
  delta: int16
  label: string

let row = Reading(channel: 7, delta: -2, label: "OK")
let expected = [
  0x83'u8,                                              # Map with three entries
  0xa7, 0x63, 0x68, 0x61, 0x6e, 0x6e, 0x65, 0x6c, 0x07, # channel = 7
  0xa5, 0x64, 0x65, 0x6c, 0x74, 0x61, 0xfe,             # delta = -2
  0xa5, 0x6c, 0x61, 0x62, 0x65, 0x6c, 0xa2, 0x4f, 0x4b  # label = "OK"
]
try:
  let wire = toMsgPack(row)
  assert wire == expected
  let copy = fromMsgPack(wire, Reading)
  assert copy.channel == 7 and copy.delta == -2 and copy.label == "OK"
  echo "Channel ", copy.channel, " changed by ", copy.delta, " (", wire.len, " bytes)"
except SerdeFailure as failure:
  panic diagnostic(failure).message
