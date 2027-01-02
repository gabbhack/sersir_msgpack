# MessagePack recipes

## Total a batch

Read the quantities in a MessagePack array and count shipped items without
building a second sequence.

```nim
import std/syncio
import sersir, sersir/series, sersir_msgpack/reader, sersir_msgpack

proc addUnits(total: var int, units: sink int) {.raises: SerdeFailure.} =
  total += units

try:
  let data = toMsgPack(@[3, 5, 2])
  var cursor = reader(data)
  var total = 0
  let count = cursor.readSeries(int, total, addUnits)
  cursor.finishRead()
  echo count, " orders, ", total, " items"
except SerdeFailure as failure:
  panic diagnostic(failure).message
```

Output: `3 orders, 10 items`

`readSeries` calls `addUnits` once per element. A failure stops the loop.
Earlier callbacks have already run, so publish the total only after
`finishRead()` succeeds. The input must fit in memory. To write an array
incrementally, give `writeSeries` the exact count up front.

## Read owned and borrowed fields

A printer only needs to keep jobs addressed to it. Inspect the destination
in place and copy a matching job into an owned value for the queue.

```nim
import std/syncio
import sersir_msgpack

type
  Job = tuple[printer: string, label: seq[byte]]
  JobView = tuple[printer: TextSpan, label: ByteSpan]

try:
  let input = toMsgPack((printer: "packing", label: @[1'u8, 3, 5]))
  let doc = fromMsgPackBorrowed(input, JobView)
  if doc[doc.value.printer] == "packing":
    let queued = fromMsgPack(input, Job)
    echo "Queued label for ", queued.printer
except SerdeFailure as failure:
  panic diagnostic(failure).message
```

Output: `Queued label for packing`

Keep `input` alive and unchanged until the last use of `doc`.
Use `fromMsgPackBorrowed` for spans. A plain `reader(input)` cannot
lend spans, so `sersir.decodeBorrowed` with that cursor raises
`unsupportedValue` when it encounters a `TextSpan` or `ByteSpan`.
The [unstable borrowing API](https://github.com/gabbhack/sersir/blob/3df11abb53214a7825e2b059308e8761a2c6d20c/docs/ownership.md#borrow-a-document)
also lets you [forward a job without a second decode](../examples/borrowed.nim).

## Reuse output storage

Encode a series of independent parcels. Here an immediate read stands in
for the tracking service that consumes each message.

```nim
import std/syncio
import sersir, sersir_msgpack

type Parcel {.serde.} = object
  order: int
  tracked: bool

let parcels = [Parcel(order: 42, tracked: true), Parcel(order: 57, tracked: false)]
var output = newSeqOfCap[byte](128)
try:
  for parcel in parcels:
    toMsgPackInto(output, parcel)
    let delivery = fromMsgPack(output, Parcel)
    if delivery.tracked:
      echo "Track order ", delivery.order
except SerdeFailure as failure:
  panic diagnostic(failure).message
```

Output: `Track order 42`

Use a [separate buffer](https://github.com/gabbhack/sersir/blob/3df11abb53214a7825e2b059308e8761a2c6d20c/docs/ownership.md#reuse-a-writer-buffer)
for output. Send each parcel before encoding the next one. If encoding
fails, `toMsgPackInto` clears the length and keeps the allocation for
the next message. If the buffer cannot grow, even a single-byte write
raises `SerdeFailure` with kind `outOfRange`.
