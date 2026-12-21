import std/[assertions, result, tables]
import sersir_msgpack/[wire, writer]
import sersir, sersir/maps
assert toMsgPack(42).get(@[]) == @[42'u8]
assert toMsgPack(-33).get(@[]) == @[0xd0'u8, 223]
assert toMsgPack(1.25'f32).get(@[]) == @[0xca'u8, 63, 160, 0, 0]
assert toMsgPack(@[0'u8, 255]).get(@[]) == @[0xc4'u8, 2, 0, 255]
assert toMsgPack(Timestamp(seconds: 0)).get(@[]) == @[0xd6'u8, 255, 0, 0, 0, 0]
var tab = initTable[int, string]()
tab[-2] = "z"
assert toMsgPack(tab).get(@[]) == @[0x81'u8, 254, 161, 122]
type X {.serde.} = object
  x: Table[int, string]
assert toMsgPack(X(x: tab)).get(@[]) == @[0x81'u8, 161, 120, 0x81, 254, 161, 122]
