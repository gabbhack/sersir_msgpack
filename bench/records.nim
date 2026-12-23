import sersir
import sersir_msgpack
import measure

type Packet[T, B] {.serde.} = object
  id: int
  label {.renamed("long_attribute_name").}: T
  data: B
const input = [0x83'u8, 162, 105, 100, 7, 179, 108, 111, 110, 103, 95, 97, 116, 116, 114, 105, 98, 117, 116, 101, 95,
  110, 97, 109, 101,
  176, 97, 98, 99, 100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112,
  164, 100, 97, 116, 97, 196, 16, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]
proc owned(): int =
  try:
    let row = fromMsgPack(input, Packet[string, seq[byte]])
    result = row.id + row.label.len + row.data.len
  except SerdeFailure as failure: panic diagnostic(failure).message
proc borrowed(): int =
  try:
    let doc = fromMsgPackBorrowed(input, Packet[TextSpan, ByteSpan])
    result = doc.value.id + doc[doc.value.label].len + doc[doc.value.data].len
  except SerdeFailure as failure: panic diagnostic(failure).message
let sample = try: fromMsgPack(input, Packet[string, seq[byte]])
  except SerdeFailure as failure: panic diagnostic(failure).message
var output {.threadvar.}: seq[byte]
proc write(): int =
  try:
    result = toMsgPack(sample).len
  except SerdeFailure as failure: panic diagnostic(failure).message
proc writeReused(): int =
  try:
    toMsgPackInto(output, sample)
    result = output.len
  except SerdeFailure as failure: panic diagnostic(failure).message
if owned() != 39 or borrowed() != 39: panic "incorrect input"
if write() != writeReused() or output != input: panic "incorrect output"
measure("owned", 10000, owned)
measure("borrowed", 10000, borrowed, noAlloc = true)
measure("write", 10000, write)
measure("write-reused", 10000, writeReused, noAlloc = true)
