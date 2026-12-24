## Run in a fresh directory with tests/interop.sh.
import checkcalls
import std/[syncio, assertions]
import sersir
import sersir_msgpack
import sersir_msgpack/value

type Event {.serde.} = object
  time: Timestamp
  id: uint64
  name: string
  raw: seq[byte]
  extra: Extension
  rates: seq[float32]
proc exchange() {.raises.} =
  let input = readFile("python.msgpack")
  var buf = newSeq[byte](input.len)
  for i, c in input: buf[i] = byte(c)
  let root = must(fromMsgPack(buf, Value))
  case root
  of ArrayValue(values):
    if values.len != 144: panic "incomplete external fixture set"
  else: panic "expected an array of independent reference values"
  writeFile("returned.msgpack", must(toMsgPack(root)))
  let event = Event(time: Timestamp(seconds: -7, nanoseconds: 999999999),
    id: high(uint64), name: "✈\0Мир", raw: @[0'u8, 193, 255],
    extra: Extension(code: 35, data: @[128'u8, 0]), rates: @[0.25'f32, -1.5'f32])
  writeFile("nimony.msgpack", must(toMsgPack(event)))
  let response = readFile("event.msgpack")
  var packed = newSeq[byte](response.len)
  for i, c in response: packed[i] = byte(c)
  try:
    let v = fromMsgPack(packed, Event)
    assert v.id == event.id and v.time.seconds == -7 and v.time.nanoseconds == 999999999
    assert v.raw == event.raw and v.name == event.name and v.rates == event.rates
    assert v.extra.code == 35 and v.extra.data == event.extra.data
  except SerdeFailure as failure: panic diagnostic(failure).message
try: exchange()
except ErrorCode as failure: panic $failure
