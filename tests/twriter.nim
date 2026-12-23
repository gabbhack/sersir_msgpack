import checkcalls
import std/[assertions, tables]
import sersir_msgpack/[wire, writer]
import sersir, sersir/maps
assert must(toMsgPack(42)) == @[42'u8]
assert must(toMsgPack(-33)) == @[0xd0'u8, 223]
assert must(toMsgPack(1.25'f32)) == @[0xca'u8, 63, 160, 0, 0]
assert must(toMsgPack(@[0'u8, 255])) == @[0xc4'u8, 2, 0, 255]
assert must(toMsgPack(Timestamp(seconds: 0))) == @[0xd6'u8, 255, 0, 0, 0, 0]
var tab = initTable[int, string]()
tab[-2] = "z"
assert must(toMsgPack(tab)) == @[0x81'u8, 254, 161, 122]
type X {.serde.} = object
  x: Table[int, string]
assert must(toMsgPack(X(x: tab))) == @[0x81'u8, 161, 120, 0x81, 254, 161, 122]
