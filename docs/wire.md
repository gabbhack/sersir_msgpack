# Wire contract

The [writer](../src/sersir_msgpack/writer.nim) emits big-endian payloads and
the shortest integer and length prefixes. Containers carry exact counts. No
backpatching. This is **not** canonical: tables have no fixed iteration order,
non-minimal input may shrink and positive signed integers may become unsigned.

| Nimony | MessagePack | Policy |
|---|---|---|
| `Opt[T]` | nil or `T` | Reject `some(nil)` on write; no distinct representation. |
| `bool` | bool | Never coerce 0/1. |
| Signed / unsigned integers | fixint, int, uint | Accept either sign family if the decoded number fits. |
| `float32`, `float64` | float32, float64 | Retain width on write. Accept either float width, NaN and infinities. Reject finite overflow on narrowing. |
| `string`, `TextSpan`, enum (including enums with gaps) | str | Validate UTF-8 even when skipping. Enums use declared strings or exact member names. |
| `seq[byte]`, `ByteSpan` | bin | Not interchangeable with str or an array of integers. `byte` aliases `uint8`. |
| `openArray[char]`, `openArray[byte]` | str, bin | Write-only slices. For a scoped read use `readChars` or `readByteSlice`. |
| Other `seq`, all fixed arrays, tuples | array | Fixed products require exact arity. Use `array[N, byte]` for a fixed array of numbers. |
| Object, native sum | map | String fields. The default is `{constructor: {fields...}}`. [Other layouts](https://github.com/gabbhack/sersir/blob/7bd946e4a15db3133e02a7406b1ce2d21be0b5b6/docs/models.md#choose-a-named-sum-layout) need a leading tag or disjoint field names. |
| `Table[K,V]` | map | Count pairs. No conversion of arbitrary keys to strings. |
| `Extension` | fixext or ext | Opaque payload, signed code. Applications should use 0..127. Code -1 requires `Timestamp`. |
| `Timestamp` | ext -1 | UTC seconds since the Unix epoch plus 0..999999999 nanoseconds. |

Timestamps use 32 bits for whole seconds in `0..2^32-1`, otherwise 64 bits
for seconds in `0..2^34-1`, otherwise 96 bits (including negative seconds).
A timestamp with any other payload length is invalid. The optional
[Value](../src/sersir_msgpack/value.nim) preserves float width, text vs binary,
opaque extensions and timestamps. Its map stores `seq[(Value, Value)]`.
It preserves semantics, not arbitrary marker choices.

## Traversal and errors

- `fromMsgPack*` requires one complete message. Empty input, marker `0xc1`,
  truncation, invalid UTF-8 and trailing bytes are errors. `0xc1` is legal
  inside a payload. Type mismatches and invalid syntax are distinct; a typed
  reader may encounter a mismatch before the rest of the input is validated.
- [Reader](../src/sersir_msgpack/reader.nim) checks each scalar length against
  remaining input before slicing or allocating. A container needs at least
  one marker per child (two per map pair). Never reserve from an unchecked
  prefix. The writer rejects lengths beyond `uint32`.
- [Decode limits](../README.md#bound-untrusted-input) apply to all reads.
  `maxDepth` counts open arrays and maps up to a hard ceiling of 128.
  `maxItems` caps each container and `maxTotalItems` caps the sum of their
  counts. Each element or map pair (including record fields) costs one item.
  Nested containers inside keys and skipped values also spend this budget.
  `maxStringBytes` counts UTF-8 bytes per string, including keys.
  `maxBinaryBytes` covers each bin or ext payload, including timestamps.
  `maxInputBytes` covers the entire supplied slice, including prefixes.
  The resulting heap size depends on the model, codecs and allocator.
- Grouped owner markers (`{.serde(...).}`, `{.deserialize(...).}`) skip unknown
  values without a tree unless `denyUnknownFields` is set. Known names match directly against input slices.
  Errors use RFC 6901 escaping for field names and string keys, indices for
  arrays and `/i/key` or `/i/value` for other map entries.
- A single immutable input backs text and byte spans. [wire.nim](../src/sersir_msgpack/wire.nim)
  re-exports the shared byte-to-char view from `sersir/binary`.
  The cursor never owns a field's lifetime. Owned `string` and `seq[byte]`
  fields copy their payloads. Escaping is not part of this format.

## Incremental use

Import `sersir`, `sersir/series` and `sersir_msgpack/[reader, writer]`.
`reader(bytes)` exposes `peekKind()`, `peekMsgKind()`, `position`, `skipValue()` and ordinary
`deserialize` operations. `reader(bytes, limits)` validates the policy and
slice length immediately. Successive values share the budget. Read before `finishRead()` to
parse a concatenated buffer. `readSeries` consumes array items one at a time;
`writeSeries` requires a count before producing the first item. This is an
**in-memory** adapter, not refillable stream I/O. See [tests](../tests/tseries.nim).
Discard state after a failure. Custom codecs must emit exactly one value and
honor counts: the writer trusts their framing, not a second validation pass.

## Reproduction

- [Limits](../tests/tlimits.nim): every prefix of a mixed value, marker sweep,
  oversized lengths, depth, range, type and extension errors.
- [Interop](../tests/interop.sh): stored `msgpack` 1.2.4 bytes cover both sides
  of marker boundaries, maps and arrays of 65,536 entries, and all timestamp
  widths. A typed exchange also checks reversed field order and float widths.
  Keep these independent inputs frozen; never regenerate them with the adapter
  under test. The original fixture generator is preserved at `01b09c3`.
- [Benchmark](../bench/records.nim): 65-byte record, integer, 16-byte text,
  16-byte binary, long key. Seven batches of 10,000 release reads. Median
  time; allocation count from the default atomic ARC allocator. Nimony 0.6.5
  (`e5cbbd77`, Linux amd64) measured two allocations for owned fields and zero
  for spans on C and native. Not a guarantee for other schemas or inputs.
