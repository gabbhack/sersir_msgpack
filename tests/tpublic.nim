import std/[assertions, result]
import sersir_msgpack

let wire = @[0x92'u8, 0xa2, 0xc3, 0xa9, 0xc4, 3, 0, 0xc1, 0xff]
assert toMsgPack(("é", @[0'u8, 193, 255])).get(@[]) == wire
assert fromMsgPack(wire, (string, seq[byte])).get(("", @[0'u8]))[0] == "é"
type Pair = tuple[name: TextSpan, payload: ByteSpan]
case fromMsgPackBorrowed(wire, Pair)
of Ok(doc):
  let text = doc[doc.value.name]
  let data = doc[doc.value.payload]
  assert cast[uint](addr text[0]) == cast[uint](addr wire[2])
  assert cast[uint](addr data[0]) == cast[uint](addr wire[6])
  assert text == "é" and data == [0'u8, 0xc1, 0xff]
  assert toMsgPack(doc).get(@[]) == wire
of Err(e): assert false, e.message

when declared(MsgReader) or declared(MsgWriter) or declared(serde) or declared(beginSeq) or
    declared(Value) or declared(checkNanos) or declared(matchField) or declared(ssWriteFlag):
  {.error: "unexpected export from sersir_msgpack".}
