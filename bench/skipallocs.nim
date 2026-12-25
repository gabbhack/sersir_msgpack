## S13 A35/A87 MessagePack benchmark matrix:
## Row & Empty x 0/8 unknown keys x 6/64 bytes,
## plus widths 5/16/64 (forward, reversed, random).
import std/[algorithm, monotimes, strutils, syncio]
import sersir, sersir_msgpack

type
  Empty {.serde.} = object
  Row {.serde.} = object
    id: int
    ok: bool
  Row5 {.serde.} = object
    alpha, beta, gamma, delta, epsilon: int
  Row16 {.serde.} = object
    f00, f01, f02, f03, f04, f05, f06, f07: int
    f08, f09, f10, f11, f12, f13, f14, f15: int
  Row64 {.serde.} = object
    f00, f01, f02, f03, f04, f05, f06, f07: int
    f08, f09, f10, f11, f12, f13, f14, f15: int
    f16, f17, f18, f19, f20, f21, f22, f23: int
    f24, f25, f26, f27, f28, f29, f30, f31: int
    f32, f33, f34, f35, f36, f37, f38, f39: int
    f40, f41, f42, f43, f44, f45, f46, f47: int
    f48, f49, f50, f51, f52, f53, f54, f55: int
    f56, f57, f58, f59, f60, f61, f62, f63: int

var wire {.threadvar.}: seq[byte]

proc measureSpread(label: string; iterations: int; run: proc (): int; noAlloc = false) =
  let expected = run()
  var times = default(array[7, int64])
  var totalAllocs = 0
  var sum = 0
  for sample in 0 ..< times.len:
    let before = allocations()
    let start = getMonoTime().ticks
    for i in 0 ..< iterations: sum += run()
    times[sample] = (getMonoTime().ticks - start) div int64(iterations)
    totalAllocs += allocations() - before
  if sum != expected * iterations * times.len: panic "unstable benchmark: " & label
  times.sort()
  let ops = iterations * times.len
  echo label, "\tmedian=", times[3], "\tmin=", times[0], "\tmax=", times[6],
    "\tallocs=", totalAllocs, "\tops=", ops, "\tchecksum=", sum
  if noAlloc and totalAllocs != 0: panic "unexpected allocations in " & label & ": " & $totalAllocs

template op(name, body: untyped) {.untyped.} =
  proc name(): int =
    try: result = body
    except SerdeFailure as failure: panic diagnostic(failure).message

op(readEmpty, (discard fromMsgPack(wire, Empty); 1))
op(readRow, fromMsgPack(wire, Row).id)
op(readRow5, fromMsgPack(wire, Row5).epsilon)
op(readRow16, fromMsgPack(wire, Row16).f15)
op(readRow64, fromMsgPack(wire, Row64).f63)

proc mpAddStr(buf: var seq[byte]; s: string) =
  if s.len <= 31: buf.add byte(0xa0 + s.len)
  else:
    buf.add 0xd9'u8
    buf.add byte(s.len)
  for c in s: buf.add byte(c)

proc mpMap(count: int): seq[byte] =
  if count <= 15: @[byte(0x80 + count)]
  else: @[0xde'u8, byte(count shr 8), byte(count and 0xff)]

proc unknownKey(keyLen, idx: int): string =
  if keyLen == 6: "ukey_" & $idx
  else: repeat("u", 62) & "_" & $idx

proc buildWithUnknowns(includeRow: bool; count, keyLen: int): seq[byte] =
  result = mpMap(count + (if includeRow: 2 else: 0))
  for i in 0 ..< count:
    mpAddStr(result, unknownKey(keyLen, i))
    result.add 0x91'u8
    result.add 1'u8
  if includeRow:
    mpAddStr(result, "id")
    result.add 42'u8
    mpAddStr(result, "ok")
    result.add 0xc3'u8

proc permute(n: int): seq[int] =
  result = @[]
  var cur = (n * 7 + 3) mod n
  var used = newSeq[bool](n)
  for step in 0 ..< n:
    while used[cur]: cur = (cur + 1) mod n
    used[cur] = true
    result.add cur
    cur = (cur + 13) mod n

proc run() {.raises: SerdeFailure.} =
  const earlySkip = not defined(sersirNoMatchedFields) and not defined(sersirNoEarlySkip)

  # A35 matrix: Row & Empty x 0/8 x 6/64 bytes
  for count in [0, 8]:
    for keyLen in [6, 64]:
      if count == 0 and keyLen == 64: continue
      let tag = if count == 0: "0" else: "8x" & $keyLen
      wire = buildWithUnknowns(true, count, keyLen)
      measureSpread("mp/Row/" & tag, 4000, readRow, noAlloc = earlySkip or count == 0)

      wire = buildWithUnknowns(false, count, keyLen)
      measureSpread("mp/Empty/" & tag, 4000, readEmpty, noAlloc = earlySkip or count == 0)

  # Widths 5, 16, 64 (forward, reversed, random)
  wire = toMsgPack(Row5(alpha: 1, beta: 2, gamma: 3, delta: 4, epsilon: 5))
  measureSpread("mp/Row5/fwd", 5000, readRow5, noAlloc = true)
  wire = mpMap(5)
  for pair in [("epsilon", 5'u8), ("delta", 4'u8), ("gamma", 3'u8), ("beta", 2'u8), ("alpha", 1'u8)]:
    mpAddStr(wire, pair[0])
    wire.add pair[1]
  measureSpread("mp/Row5/rev", 5000, readRow5, noAlloc = true)

  wire = toMsgPack(Row16(f15: 15))
  measureSpread("mp/Row16/fwd", 3000, readRow16, noAlloc = true)
  wire = mpMap(16)
  for idx in permute(16):
    mpAddStr(wire, "f" & (if idx < 10: "0" else: "") & $idx)
    wire.add byte(idx)
  measureSpread("mp/Row16/rand", 3000, readRow16, noAlloc = true)

  wire = toMsgPack(Row64(f63: 63))
  measureSpread("mp/Row64/fwd", 1000, readRow64, noAlloc = true)
  wire = mpMap(64)
  for i in countdown(63, 0):
    mpAddStr(wire, "f" & (if i < 10: "0" else: "") & $i)
    wire.add byte(i)
  measureSpread("mp/Row64/rev", 1000, readRow64, noAlloc = true)
  wire = mpMap(64)
  for idx in permute(64):
    mpAddStr(wire, "f" & (if idx < 10: "0" else: "") & $idx)
    wire.add byte(idx)
  measureSpread("mp/Row64/rand", 1000, readRow64, noAlloc = true)

try: run()
except SerdeFailure as failure: panic diagnostic(failure).message
