# Wire contract

## Exchange a timestamp

Use `Timestamp` when another service sends MessagePack extension `-1`.
Seconds and nanoseconds travel together, including dates before 1970.

```nim
import std/syncio
import sersir_msgpack

try:
  let sent = Timestamp(seconds: 1_700_000_000, nanoseconds: 125_000_000)
  let data = toMsgPack(sent)
  let sentAt = fromMsgPack(data, Timestamp)
  echo sentAt.seconds, " seconds + ", sentAt.nanoseconds, " ns since the Unix epoch"
except SerdeFailure as failure:
  panic diagnostic(failure).message
```

Output: `1700000000 seconds + 125000000 ns since the Unix epoch`

The writer chooses the smallest form that preserves the instant.

| Payload | When the writer uses it |
| --- | --- |
| 32 bits | Whole seconds in `0..2^32-1` |
| 64 bits | Other times with seconds in `0..2^34-1` |
| 96 bits | Negative seconds and later dates |

The reader accepts longer headers such as `ext8` for a 4-byte payload.
Only 4-, 8- and 12-byte payloads are valid. Nanoseconds must be
in `0..999999999`.

## Match a peer's types

| Nimony | MessagePack | Policy |
|---|---|---|
| `Opt[T]` | nil or `T` | Writing `some(none[int]())` raises `unsupportedValue` because it would decode as outer `none`. |
| `bool` | bool | Never coerce 0/1. |
| Signed / unsigned integers | fixint, int, uint | Accept either sign family if the decoded number fits. |
| `float32`, `float64` | float32, float64 | Retain width on write. Accept either float width, NaN and infinities. Reject finite overflow on narrowing. |
| `string`, `TextSpan`, enum (including enums with gaps) | str | Validate UTF-8 even when skipping. Enums use declared strings or exact member names. |
| `seq[byte]`, `ByteSpan` | bin | Not interchangeable with str or an array of integers. `byte` aliases `uint8`. |
| `openArray[char]`, `openArray[byte]` | str, bin | Write-only slices. For a scoped read use `readChars` or `readByteSlice`. |
| Other `seq`, all fixed arrays, tuples | array | Fixed arrays and tuples require the exact element count. Use `array[N, byte]` for a fixed array of numbers. |
| Object, native sum | map | Field names are strings. The default for a sum is `{constructor: {fields...}}`. [Other layouts](https://github.com/gabbhack/sersir/blob/5b3984ab14894e2879903ced3c46c3feb0b72852/docs/models.md#choose-a-named-sum-layout) need a leading tag or disjoint field names. |
| `Table[K,V]` | map | Count pairs. No conversion of arbitrary keys to strings. |
| `Extension` | fixext or ext | Opaque payload, signed code. Applications should use 0..127. Code -1 requires `Timestamp`. |
| `Timestamp` | ext -1 | [Select the smallest lossless representation](#exchange-a-timestamp). |

The [writer](../src/sersir_msgpack/writer.nim) uses big-endian numbers,
the shortest integer and length prefixes, and exact container counts.
Keep the original message if its exact representation matters. A table
can change order, a long prefix can shrink and a positive signed integer
can become unsigned.

The optional [Value tree](../src/sersir_msgpack/value.nim) preserves
floating-point width, text and binary types, opaque extensions and
timestamps. Its maps use `seq[(Value, Value)]`.
See [how to choose a map representation](guide.md#choose-a-map-representation).

## Interpret a read failure

- `fromMsgPack` and `fromMsgPackBorrowed` require one complete message.
  Empty input, truncation, invalid UTF-8 and trailing data fail. Marker
  `0xc1` is reserved but may occur inside a payload. A type mismatch can
  surface before the reader checks the remaining input for syntax errors.
- The [reader](../src/sersir_msgpack/reader.nim) checks each scalar length
  against the remaining input before slicing or allocating. A container
  needs one marker per child and two per map pair. The writer rejects
  lengths beyond `uint32`.
- `MaxDepth = 128` caps the number of open arrays, maps and records.
  The reader uses `min(limits.maxDepth, MaxDepth)` for typed values,
  trees and skipped values. The writer also stops at 128. Exceeding
  either limit raises `outOfRange`.
- [Budget for binary payloads](guide.md#bound-a-binary-payload) and for
  the decoded model. For [diagnostics](https://github.com/gabbhack/sersir/blob/5b3984ab14894e2879903ced3c46c3feb0b72852/docs/limits.md#find-the-failing-field),
  string keys use RFC 6901 escaping. Other map entries use `/i/key` or `/i/value`.

## Work with a cursor

For [consecutive messages](guide.md#read-consecutive-messages), supply
the complete batch in memory. `reader(input, limits)` checks the policy and slice length immediately.
`peekKind()` reports the general type and `peekMsgKind()` distinguishes
MessagePack markers. `position` reports the current offset. `skipValue()`
consumes one value. [See the cursor in use](../examples/cursor.nim).

Call `finishRead()` after the last value and discard the cursor on
failure. A [custom writer](https://github.com/gabbhack/sersir/blob/5b3984ab14894e2879903ced3c46c3feb0b72852/docs/codecs.md)
must honor container counts. The adapter trusts those counts. The adapter raises
`invalidValue` for negative container counts, negative element, pair or
field lookups, field lookups outside records and attempts to close a
container with none open.
