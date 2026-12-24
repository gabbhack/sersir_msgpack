## Distinguish the fixed cost of constructing a reader from the cost of
## checking the boundary of each element in a long sequence.
import sersir, sersir_msgpack, measure

const fixedInput = [0x94'u8, 1, 2, 3, 4]
var input {.threadvar.}: seq[byte]

proc fixed(): int =
  try:
    let xs = fromMsgPack(fixedInput, array[4, int])
    result = xs[0] + xs[3]
  except SerdeFailure as failure: panic diagnostic(failure).message

proc sequence(): int =
  try:
    let xs = fromMsgPack(input, seq[int])
    result = xs.len + xs[0] + xs[xs.high]
  except SerdeFailure as failure: panic diagnostic(failure).message

try:
  var expected: seq[int] = @[]
  for i in 0 ..< 1024: expected.add i mod 32
  input = toMsgPack(expected)
  if fromMsgPack(fixedInput, array[4, int]) != [1, 2, 3, 4]: panic "array changed"
  if fromMsgPack(input, seq[int]) != expected: panic "sequence changed"
except SerdeFailure as failure: panic diagnostic(failure).message

measure("fixed/4", 10000, fixed, noAlloc = true)
measure("sequence/1024", 400, sequence)
