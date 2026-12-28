# MessagePack guide

Import `sersir` for model annotations and `sersir_msgpack` for typed
messages. The adapter works directly on a byte slice.
[Run the examples](../examples/README.md) from this repository.

## Read and write a record

In [reading.nim](../examples/reading.nim), `toMsgPack(row)` produces a
26-byte message. Its first byte, `0x83`, announces three map entries.
`fromMsgPack(bytes, Reading)` matches fields by their UTF-8 names, so the
sender can change their order. Unknown fields are validated and skipped
unless the model requests `denyUnknownFields`.

A complete read consumes exactly one message. A second message in the
same slice raises `trailingData`. For a sequence of messages, use a
[cursor](#read-consecutive-messages).

## Choose a map representation

| Target | Key type | Duplicate keys |
| --- | --- | --- |
| A model marked `{.serde.}` | Declared field names and accepted aliases | Repeating a field fails. |
| `Table[K, V]` from `std/tables` with `sersir/maps` | A hashable `K` with a codec | Equal decoded keys fail. |
| `Value` from `sersir_msgpack/value` | Any MessagePack value, including a map or array | An ordered sequence of pairs preserves duplicates. |

[maps.nim](../examples/maps.nim) reads two entries with the integer key
`7`. A table reports `duplicateField` at `/1/key`. A `Value` tree retains
both entries. The typed API loads the tree module only if you import it.

## Choose a payload type

- `string` uses `str` and requires valid UTF-8. `seq[byte]` uses `bin`.
  Use `array[N, byte]` for an array of individual numbers.
- `Timestamp` uses extension code `-1` and carries Unix seconds plus
  nanoseconds. For application data, use `Extension` with code `0..127`.
- Integer and length prefixes use the shortest representation on write.
  A valid input can shrink when you encode it again. Keep the original
  bytes if the exact representation matters.

For a result that outlives the input, use `fromMsgPack` with owned fields.
To inspect payloads in place, use `fromMsgPackBorrowed` with `TextSpan` or
`ByteSpan`. [borrowed.nim](../examples/borrowed.nim) uses both. Resolve each
range on its own document, for example `doc[doc.value.samples]`.

Borrowing is experimental. Keep the input stable and the document by value.
Containers can hold offsets such as `seq[TextSpan]`. Avoid retaining raw
slices in a `seq` or `ref`. Pass the whole document when encoding it.

`toMsgPackInto(output, value)` reuses a separate `seq[byte]`. Send or
consume the bytes before the next write. A `SerdeFailure` leaves the buffer
empty and reusable.

## Read consecutive messages

[cursor.nim](../examples/cursor.nim) imports `sersir_msgpack/reader`,
opens `reader(input, limits)` and uses `peekMsgKind()` to decide whether
to skip a map. Call `deserialize` for each wanted value and `finishRead()`
once at the end. Discard the cursor after a failure. The input must already
be in memory. `sersir/series` can process an array one item at a time.

## Decode limits

Set `maxInputBytes` for the entire slice, `maxStringBytes` per UTF-8 string
and `maxBinaryBytes` per binary or extension payload. `maxItems` applies
per array or map. `maxTotalItems` counts elements and pairs across all
containers, including skipped values. Successive reads on one cursor share
the budget. By default only depth is bounded, at 128 open containers.

Catch `SerdeFailure` and inspect `diagnostic(failure)` for the kind,
message and path. Limits are inclusive. Zero allows zero, a negative limit
raises `invalidValue` and exceeding a limit raises `outOfRange`.

See the [wire contract](wire.md) for marker widths, numeric conversions
and timestamp formats. For application types, see
[writing a custom codec](https://github.com/gabbhack/sersir/blob/13115ec162a98925f8fe2970442059b07ca25044/docs/codecs.md).
