## Run from interop.py in a fresh directory, not as a library dependency.
import std/[syncio, assertions, result]
import sersir/derive
import sersir_msgpack
import sersir_msgpack/value

serde:
  type Event = object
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
  case fromMsgPack(buf, Value)
  of Ok(root):
    case toMsgPack(root)
    of Ok(bytes): writeFile("returned.msgpack", bytes)
    of Err(e): panic e.message
  of Err(e): panic e.path & e.message
  let event = Event(time: Timestamp(seconds: -7, nanoseconds: 999999999),
    id: high(uint64), name: "✈\0Мир", raw: @[0'u8, 193, 255],
    extra: Extension(code: 35, data: @[128'u8, 0]), rates: @[0.25'f32, -1.5'f32])
  case toMsgPack(event)
  of Ok(bytes): writeFile("nimony.msgpack", bytes)
  of Err(e): panic e.message
  let response = readFile("event.msgpack")
  var packed = newSeq[byte](response.len)
  for i, c in response: packed[i] = byte(c)
  case fromMsgPack(packed, Event)
  of Ok(v):
    assert v.id == event.id and v.time.seconds == -7 and v.time.nanoseconds == 999999999
    assert v.raw == event.raw and v.name == event.name and v.rates == event.rates
    assert v.extra.code == 35 and v.extra.data == event.extra.data
  of Err(e): panic e.message
try: exchange()
except ErrorCode as failure: panic $failure
