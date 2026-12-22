import checkcalls
import std/[assertions, tables]
import sersir, sersir/maps
import sersir_msgpack

assert must(fromMsgPack([0x2a'u8], int)) == 42
assert must(fromMsgPack([0xd0'u8, 223], int8)) == -33
assert must(fromMsgPack([0xca'u8, 63, 160, 0, 0], float32)) == 1.25'f32
assert must(fromMsgPack([0xc4'u8, 2, 0, 255], seq[byte])) == @[0'u8, 255]
assert must(fromMsgPack([0xd6'u8, 255, 0, 0, 0, 1], Timestamp)).seconds == 1
assert must(fromMsgPack([0x81'u8, 254, 161, 122], Table[int, string])).getOrDefault(-2, "") == "z"
type X {.serde.} = object
  x: Table[int, string]
let wire = @[0x81'u8, 161, 120, 0x81, 254, 161, 122]
try:
  let x = fromMsgPack(wire, X)
  assert must(toMsgPack(x)) == wire
except SerdeFailure as failure: panic diagnostic(failure).message
