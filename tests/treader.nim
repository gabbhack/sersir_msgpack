import std/[assertions, result, tables]
import sersir, sersir/maps
import sersir_msgpack

assert fromMsgPack([0x2a'u8], int).get(0) == 42
assert fromMsgPack([0xd0'u8, 223], int8).get(0'i8) == -33
assert fromMsgPack([0xca'u8, 63, 160, 0, 0], float32).get(0.0'f32) == 1.25'f32
assert fromMsgPack([0xc4'u8, 2, 0, 255], seq[byte]).get(@[]) == @[0'u8, 255]
assert fromMsgPack([0xd6'u8, 255, 0, 0, 0, 1], Timestamp).get(default(Timestamp)).seconds == 1
assert fromMsgPack([0x81'u8, 254, 161, 122], Table[int, string]).get(initTable[int, string]()).getOrDefault(-2, "") == "z"
type X {.serde.} = object
  x: Table[int, string]
let wire = @[0x81'u8, 161, 120, 0x81, 254, 161, 122]
case fromMsgPack(wire, X)
of Ok(x): assert toMsgPack(x).get(@[]) == wire
of Err(e): assert false, e.message
