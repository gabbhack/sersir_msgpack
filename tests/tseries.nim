import std/assertions
import sersir
import sersir/series
import sersir_msgpack/[reader, writer]

proc next(n: var int): int {.raises: SerdeFailure.} =
  inc n
  result = n
proc total(n: var int; item: sink int) {.raises: SerdeFailure.} = n += item
proc run() {.raises: SerdeFailure.} =
  var i = 0
  var s = writer()
  s.writeSeries(1000, i, next)
  let wire = s.finishWrite()
  assert wire[0] == 0xdc and wire[1] == 3 and wire[2] == 232
  var sum = 0
  var d = reader(wire)
  assert d.readSeries(int, sum, total) == 1000 and sum == 500500
  d.finishRead()
  let frames = @[0xa1'u8, 97, 0x91, 63, 0xc3]
  var state = reader(frames)
  assert state.peekMsgKind() == mpString and state.peekKind() == vkString and state.position == 0
  assert deserialize(state, string) == "a" and state.position == 2
  state.skipValue()
  assert state.position == 4 and deserialize(state, bool)
  state.finishRead()
try: run()
except SerdeFailure as failure: assert false, failure.msg
