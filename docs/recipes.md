# MessagePack recipes

Each block runs on its own. After [installation](../README.md#install),
save one as `example.nim` and run `nimony c -r example.nim`.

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

The borrowing API is unstable. Keep the document by value and the input stable.
Use the original document to resolve offsets such as `doc[doc.value.label]`.
Containers can hold offsets like `seq[TextSpan]`. Avoid retaining raw slices
in a `seq` or `ref`.

If you only forward a job, pass the whole document to the writer.
[borrowed.nim](../examples/borrowed.nim) shows how to do that with a
separate output buffer.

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

`toMsgPackInto` replaces the buffer contents. Send or consume each message
before the next write. Keep the buffer separate from the source.
A `SerdeFailure` leaves the buffer empty and ready for reuse.

## Keep a flat message when the model changes

A label printer expects `order` and `courier` at the top level. You can
group shared fields into a header and give each order ID a dedicated type
without changing the printer.

```nim
import std/syncio
import sersir, sersir_msgpack

type
  OrderId {.serde(transparent).} = object
    value: int
  Header {.serde(flattenable).} = object
    order: OrderId
  Shipment {.serde.} = object
    header {.flatten.}: Header
    courier: string
  OldLabel {.serde.} = object
    order: int
    courier: string

try:
  let header = Header(order: OrderId(value: 42))
  let data = toMsgPack(Shipment(header: header, courier: "DHL"))
  let label = fromMsgPack(data, OldLabel)
  echo label.courier, " label for order ", label.order
except SerdeFailure as failure:
  panic diagnostic(failure).message
```

Output: `DHL label for order 42`

`flatten` exposes the header fields in the enclosing map. `transparent`
writes the order number directly. Neither wrapper adds a key, a path
segment or a level of nesting. See
[transparent wrappers and flat records](https://github.com/gabbhack/sersir/blob/ca337c10d19997dac99c889c3effdffab061eea7/docs/annotations.md#transparent-wrappers-and-flat-records).

[Read numeric map keys](guide.md#choose-a-map-representation) · [Handle duplicates](../examples/maps.nim) · [Limit input](guide.md#decode-limits)
