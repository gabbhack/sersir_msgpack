import checkcalls
import std/assertions
import sersir_msgpack

let wire = @[0x92'u8, 0xa2, 0xc3, 0xa9, 0xc4, 3, 0, 0xc1, 0xff]
assert must(toMsgPack(("é", @[0'u8, 193, 255]))) == wire
assert must(fromMsgPack(wire, (string, seq[byte])))[0] == "é"
type Pair = tuple[name: TextSpan, payload: ByteSpan]
try:
  let doc = fromMsgPackBorrowed(wire, Pair)
  let text = doc[doc.value.name]
  let data = doc[doc.value.payload]
  assert cast[uint](addr text[0]) == cast[uint](addr wire[2])
  assert cast[uint](addr data[0]) == cast[uint](addr wire[6])
  assert text == "é" and data == [0'u8, 0xc1, 0xff]
  assert must(toMsgPack(doc)) == wire
except SerdeFailure as failure: panic diagnostic(failure).message

when declared(MsgReader) or declared(MsgWriter) or declared(serde) or declared(beginSeq) or
    declared(Value) or declared(checkNanos) or declared(matchField) or declared(ssWriteFlag):
  {.error: "unexpected export from sersir_msgpack".}

when declared(closed) or declared(Result) or declared(Ok) or declared(Err):
  {.error: "unexpected internal or result export".}
