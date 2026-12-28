import std/[assertions, syncio]
import sersir, sersir_msgpack

type Packet[Name, Payload] {.serde.} = object
  device: Name
  samples: Payload

try:
  let packet = Packet[string, seq[byte]](device: "probe-7", samples: @[23'u8, 24, 21])
  let input = toMsgPack(packet)
  let doc = fromMsgPackBorrowed(input, Packet[TextSpan, ByteSpan])

  # Route by name without copying the payload into an owned sequence.
  if doc[doc.value.device] == "probe-7":
    var output = newSeqOfCap[byte](64)
    toMsgPackInto(output, doc)
    assert output == input
    echo "Forwarded ", doc[doc.value.samples].len, " samples from probe-7"
except SerdeFailure as failure:
  panic diagnostic(failure).message
