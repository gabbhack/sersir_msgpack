# MessagePack guide

<!-- cover -->

Send a shipping update from a warehouse to a customer.

```nim
import std/syncio
import sersir, sersir_msgpack

type Shipment {.serde.} = object
  order: uint32
  courier: string

try:
  let sent = Shipment(order: 42, courier: "DHL")
  let data = toMsgPack(sent)
  let s = fromMsgPack(data, Shipment)
  echo "Order ", s.order, " shipped via ", s.courier
except SerdeFailure as failure:
  panic diagnostic(failure).message
```

Output: `Order 42 shipped via DHL`

<!-- cover -->

## Track a shipment

[Run the example with Sersir MessagePack](https://github.com/gabbhack/sersir/blob/3df11abb53214a7825e2b059308e8761a2c6d20c/docs/start.md#install).
The warehouse sends a map with keys `order` and `courier`. The receiver
can read them in either order. Add a field to the sender and try
[a receiver that reads only selected keys](../examples/reading.nim).

To group `order` and `courier` in a header while keeping the message
flat, [flatten the header](https://github.com/gabbhack/sersir/blob/3df11abb53214a7825e2b059308e8761a2c6d20c/docs/annotations.md#transparent-wrappers-and-flat-records).

## Choose a map representation

For a stock count keyed by product ID, keep the keys as numbers. Import
`sersir/maps` to encode and decode a `Table`.

```nim
import std/[syncio, tables]
import sersir/maps, sersir_msgpack

var stock = initTable[int, int]()
stock[42] = 8
stock[57] = 3

try:
  let data = toMsgPack(stock)
  let items = fromMsgPack(data, Table[int, int])
  echo "Units of product 42: ", items.getOrDefault(42, 0)
except SerdeFailure as failure:
  panic diagnostic(failure).message
```

Output: `Units of product 42: 8`

| What you need | Decode into | Repeated keys |
| --- | --- | --- |
| Known fields and aliases | A `{.serde.}` model | A second occurrence of a known field fails, even under an alias. |
| A lookup by a hashable key with a codec | `Table[K, V]` | Equal decoded keys fail. |
| Arbitrary keys, including arrays or maps | `Value` from `sersir_msgpack/value` | An ordered sequence of pairs preserves every entry. |

Only programs importing `sersir_msgpack/value` load the tree API.
[Compare the table and tree on a duplicate key](../examples/README.md).

## Choose a payload type

For a device that sends raw samples in a single binary payload, use `seq[byte]`.

```nim
import std/syncio
import sersir_msgpack

try:
  let data = toMsgPack(@[18'u8, 24, 21])
  let samples = fromMsgPack(data, seq[byte])
  if samples.len > 0:
    echo "Latest sample: ", samples[^1]
except SerdeFailure as failure:
  panic diagnostic(failure).message
```

Output: `Latest sample: 21`

If the sender writes an array of numbers, use `array[N, byte]` instead.
Check the [wire types](wire.md#match-a-peers-types) when matching another
implementation. For temporary access, [borrow a label](recipes.md#read-owned-and-borrowed-fields)
or [reuse a buffer](recipes.md#reuse-output-storage).

## Read consecutive messages

`fromMsgPack` reads one complete message. An extra value raises
`trailingData`. If a batch contains a product code followed by a stock
count, read both from one cursor.

```nim
import std/syncio
import sersir, sersir_msgpack/[reader, writer]

try:
  var sender = writer()
  serialize(sender, "SKU-42")
  serialize(sender, 8)
  let batch = sender.finishWrite()

  var cursor = reader(batch)
  let sku = deserialize(cursor, string)
  let stock = deserialize(cursor, int)
  cursor.finishRead()
  echo sku, " has ", stock, " units left"
except SerdeFailure as failure:
  panic diagnostic(failure).message
```

Output: `SKU-42 has 8 units left`

Use [cursor operations](wire.md#work-with-a-cursor) to inspect an
optional field or [read a single array incrementally](recipes.md#total-a-batch).
All reads on one cursor share the same budget.

## Bound a binary payload

A packet can contain text and a binary attachment. Limit the attachment
separately, even when both fit in the message budget.

```nim
import std/syncio
import sersir, sersir_msgpack

type Packet {.serde.} = object
  label: string
  data: seq[byte]

let limits = DecodeLimits(maxBinaryBytes: 2, maxInputBytes: 128)
try:
  let packet = Packet(label: "samples", data: @[18'u8, 24, 21])
  discard fromMsgPack(toMsgPack(packet), Packet, limits)
except SerdeFailure as failure:
  let err = diagnostic(failure)
  echo err.kind, " at ", err.path
```

Output: `outOfRange at /data`

`maxBinaryBytes` also applies to extensions, including timestamps. Input
size includes all prefixes. Map pairs count once, including pairs in
skipped values. See [all decode limits](https://github.com/gabbhack/sersir/blob/3df11abb53214a7825e2b059308e8761a2c6d20c/docs/limits.md#bound-a-decode).

The reader and writer allow up to **128** nested arrays, maps and records.
The root container counts as one. Set `DecodeLimits(maxDepth: 0)` to allow
only scalars. A larger `maxDepth` cannot raise the adapter's ceiling.
