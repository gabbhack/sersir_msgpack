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

The reader rejects other payload lengths and nanosecond values outside
`0..999999999`. Use `Extension` with a code from 0 to 127 for your own data.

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
| Object, native sum | map | Field names are strings. The default for a sum is `{constructor: {fields...}}`. [Other layouts](https://github.com/gabbhack/sersir/blob/ca337c10d19997dac99c889c3effdffab061eea7/docs/models.md#choose-a-named-sum-layout) need a leading tag or disjoint field names. |
| `Table[K,V]` | map | Count pairs. No conversion of arbitrary keys to strings. |
| `Extension` | fixext or ext | Opaque payload, signed code. Applications should use 0..127. Code -1 requires `Timestamp`. |
| `Timestamp` | ext -1 | UTC seconds since the Unix epoch plus 0..999999999 nanoseconds. |

The [writer](../src/sersir_msgpack/writer.nim) uses big-endian numbers,
the shortest integer and length prefixes, and exact container counts.
Keep the original message if its exact representation matters. A table
can change order, a long prefix can shrink and a positive signed integer
can become unsigned.

The optional [Value tree](../src/sersir_msgpack/value.nim) preserves
floating-point width, text and binary types, opaque extensions and
timestamps. Its `seq[(Value, Value)]` maps preserve order and duplicates.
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
- [Decode limits](guide.md#decode-limits) count every element and pair,
  including record fields and containers inside keys and skipped values.
  Depth has a hard ceiling of 128. Binary limits include timestamps. Input
  limits include all prefixes. Memory use also depends on the target type,
  codecs and allocator.
- Record readers match names against the input and skip unknown values
  without building a tree unless you set `denyUnknownFields`. Error paths
  use RFC 6901 escaping for field names and string keys, indices for arrays
  and `/i/key` or `/i/value` for other map entries.

## Work with a cursor

Use [one cursor for consecutive messages](guide.md#read-consecutive-messages)
or [process one array incrementally](recipes.md#total-a-batch).
`reader(input, limits)` checks the policy and slice length immediately.
`peekKind()` reports the general type and `peekMsgKind()` distinguishes
MessagePack markers. `position` reports the current offset. `skipValue()`
consumes one value. Reads share a budget. Call `finishRead()` after the
last value and discard the cursor on failure.

The complete input must be in memory. Owned strings and binary payloads
copy their data. [Borrowed spans](recipes.md#read-owned-and-borrowed-fields)
refer to the same immutable input. Custom codecs must emit exactly one
value and honor container counts. The writer trusts those counts.
