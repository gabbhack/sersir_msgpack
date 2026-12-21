import std/[assertions, result]
import sersir_msgpack
import sersir_msgpack/value

let wire = @[0x83'u8, 0x91, 1, 0xc3, 0x91, 1, 0xc0, 0x81, 0xa0, 0xc2, 0xc4, 1, 0xc1]
case fromMsgPack(wire, Value)
of Ok(root):
  case root
  of MapValue(pairs):
    assert pairs.len == 3
    case pairs[1][1]
    of NilValue(): discard
    else: assert false
  else: assert false
  assert toMsgPack(root).get(@[]) == wire
of Err(e): assert false, e.message

let array = ArrayValue(items: @[NilValue(), BoolValue(flag: false), IntValue(signed: -32),
    UIntValue(unsigned: high(uint64)), Float32Value(single: 0.125'f32), Float64Value(double: -0.5),
    ExtValue(extension: Extension(code: 3, data: @[1'u8])), TimeValue(timestamp: Timestamp(seconds: -30)),
    StringValue(text: "Hello"), BinaryValue(data: @[9'u8])])
let encoded = toMsgPack(array).get(@[])
assert encoded[0] == 0x9a
assert toMsgPack(fromMsgPack(encoded, Value).get(NilValue())).get(@[]) == encoded
