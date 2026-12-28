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

## Read and write a record

Save the example above as `example.nim`. With [Nimony and Pnak](https://github.com/gabbhack/sersir/blob/66d8889b1f894bfc6b1b4cf3a4d27782850db401/docs/compiler.md)
installed, run these commands in a new directory for the 1.0 release candidate.

```sh
echo 'requires "https://github.com/gabbhack/sersir_msgpack#release/1.0-work"' >> app.nimble
pnak fetch
nimony c -r example.nim
```

Once 1.0 reaches `main`, omit `#release/1.0-work`. See [installation](../README.md#install)
for an existing project.

A warehouse sends the order number and courier to a notification service.

`toMsgPack` writes a map with keys `order` and `courier`. The receiver
matches names, so their order can change. If the warehouse adds a field,
the service still works. It validates and skips the extra value. Use
`{.serde(denyUnknownFields).}` if an unexpected name should fail.

See [reading.nim](../examples/reading.nim) for a receiver that reads only
the fields needed for an alert.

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

[maps.nim](../examples/maps.nim) finds two sensors on channel 7. A table
reports `duplicateField` at `/1/key`. Reading the same message as a `Value`
lets you show both names. Only programs importing that module load the tree API.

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

- `seq[byte]` uses MessagePack `bin`. Use `array[N, byte]` if the sender
  writes an array of individual numbers.
- `string` uses `str` and requires valid UTF-8.
- `Timestamp` carries Unix seconds and nanoseconds. For an application
  extension, use `Extension` with a code from 0 to 127.

Owned fields can outlive the input. For temporary access, see how to
[borrow a payload](recipes.md#read-owned-and-borrowed-fields) and
[reuse an output buffer](recipes.md#reuse-output-storage).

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

Call `finishRead()` once after the last value. Discard the cursor after
a failure. [cursor.nim](../examples/cursor.nim) uses `peekMsgKind()` and
`skipValue()` to handle an optional map. For one array of many items,
[process each element as you read it](recipes.md#total-a-batch).

## Decode limits

Cap status strings at eight UTF-8 bytes. The second value is too long,
so the diagnostic points to index 1.

```nim
import std/syncio
import sersir_msgpack

let limits = DecodeLimits(maxDepth: 4, maxItems: 20, maxTotalItems: 50,
    maxStringBytes: 8, maxBinaryBytes: 1024, maxInputBytes: 4096)

try:
  let data = toMsgPack(@["ready", "delivered"])
  discard fromMsgPack(data, seq[string], limits)
except SerdeFailure as failure:
  let err = diagnostic(failure)
  echo err.path, ": ", err.message
```

Output: `/1: string byte limit exceeded`

`diagnostic(failure)` gives you a kind, a path and a message. Use the
kind for decisions. An exceeded limit raises `outOfRange`. Zero allows
zero and negative limits raise `invalidValue`.

By default, only depth is bounded, at 128 open containers. `maxInputBytes`
covers the entire slice. `maxStringBytes` applies per string, including
keys. `maxBinaryBytes` applies per binary or extension payload. `maxItems`
caps each array or map. `maxTotalItems` counts elements and pairs across
all containers, including skipped values. Reads on one cursor share the
budget.

[Wire format](wire.md) · [Write a codec](https://github.com/gabbhack/sersir/blob/66d8889b1f894bfc6b1b4cf3a4d27782850db401/docs/codecs.md) · [More examples](../examples/README.md)
