import std/[assertions, syncio]
import sersir, sersir_msgpack

type Packet[Name, Payload] {.serde.} = object
  device: Name
  samples: Payload

let packet = Packet[string, seq[byte]](device: "probe-7", samples: @[0'u8, 255, 13])
try:
  let input = toMsgPack(packet)
  let doc = fromMsgPackBorrowed(input, Packet[TextSpan, ByteSpan])
  assert doc[doc.value.device] == "probe-7"
  assert doc[doc.value.samples] == [0'u8, 255, 13]

  # The document resolves both spans. Use a separate buffer for the next hop.
  var output = newSeqOfCap[byte](64)
  toMsgPackInto(output, doc)
  assert output == input
  echo "Forwarded ", doc[doc.value.samples].len, " sample bytes"
except SerdeFailure as failure:
  panic diagnostic(failure).message
