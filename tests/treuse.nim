import std/assertions
import sersir, sersir_msgpack
from boundarymodel import Reading

type Row {.serde.} = object
  items: seq[Reading]

var output = newSeqOfCap[byte](128)
try:
  let label = "a long string that spans several bytes"
  toMsgPackInto(output, label)
  assert output == toMsgPack(label)
  let original = cast[uint](addr output[0])
  toMsgPackInto(output, Reading(8))
  assert output == @[7'u8] and cast[uint](addr output[0]) == original

  let input = [0x92'u8, 0xa2, 195, 169, 0xc4, 3, 0, 1, 255]
  let doc = fromMsgPackBorrowed(input, (TextSpan, ByteSpan))
  toMsgPackInto(output, doc)
  assert output == input and cast[uint](addr output[0]) == original

  try:
    toMsgPackInto(output, Row(items: @[Reading(8), Reading(0)]))
    panic "expected write failure"
  except SerdeFailure as failure:
    let error = diagnostic(failure)
    assert error.kind == invalidValue and error.path == "/items/1"
    assert output.len == 0 and cast[uint](output.rawData) == original
  toMsgPackInto(output, label)
  assert output == toMsgPack(label) and cast[uint](addr output[0]) == original

  let invalid = borrowed(input, Timestamp(nanoseconds: 1000000000))
  try:
    toMsgPackInto(output, invalid)
    panic "expected borrowed write failure"
  except SerdeFailure as failure:
    assert diagnostic(failure).kind == invalidValue and output.len == 0
    assert cast[uint](output.rawData) == original
  toMsgPackInto(output, doc)
  assert output == input and cast[uint](addr output[0]) == original
except SerdeFailure as failure: panic diagnostic(failure).message
