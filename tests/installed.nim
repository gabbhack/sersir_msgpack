## Standalone MessagePack consumer compiled by pnak.sh with the allocation counter enabled.
import std/[strutils, syncio]
import sersir, sersir/keys, sersir_msgpack

when SersirProtocolVersion != 4 or not declared(matchKey):
  {.error: "Expected Sersir Protocol 4 with key lookup".}

type
  Record {.serde.} = object
    id: int
    ok: bool

  Recipient = object
    case
    of ChatNumber: number: int64
    of Channel: username: string

proc deserialize*[D: KindReader](d: var D; t: typedesc[Recipient]): Recipient {.raises: SerdeFailure.} =
  case d.peekKind()
  of vkNumber: result = Recipient.ChatNumber(number: deserialize(d, int64))
  of vkString: result = Recipient.Channel(username: deserialize(d, string))
  else: reject(wrongType, "expected chat ID or username")

# Independent wire: map of 8x64B unknown keys + id: 42 + ok: true
var input: seq[byte] = @[0x8a'u8]
for i in 0 ..< 8:
  let key = repeat("u", 62) & "_" & $i
  input.add 0xd9'u8
  input.add byte(key.len)
  for c in key: input.add byte(c)
  input.add 0x91'u8
  input.add 1'u8
for b in [0xa2'u8, byte('i'), byte('d'), 42, 0xa2, byte('o'), byte('k'), 0xc3]:
  input.add b
let expectedWire = @[0x82'u8, 0xa2, byte('i'), byte('d'), 42, 0xa2, byte('o'), byte('k'), 0xc3]

try:
  let before = allocations()
  let record = fromMsgPack(input, Record)
  if allocations() != before: panic "skipping unknown keys allocated memory"
  if record.id != 42 or not record.ok or toMsgPack(record) != expectedWire:
    panic "unexpected record"
  case fromMsgPack([0xa5'u8, byte('@'), byte('n'), byte('e'), byte('w'), byte('s')], Recipient)
  of Channel(name):
    if name != "@news": panic "unexpected recipient"
  else: panic "expected Channel"
except SerdeFailure as failure: panic diagnostic(failure).message
echo "installed sersir_msgpack OK"
