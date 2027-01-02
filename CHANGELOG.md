# Changelog

## 1.0.0-rc.3

- Reject negative cursor positions and counts, closing a container
  outside a frame, and field lookups outside a record. Check the marker
  before the depth limit. The nesting ceiling remains 128.
- Validate literal field names at compile time. Evaluate the writer
  before the field position, each exactly once.
- Copy text, binary and extension payloads in blocks. A failed buffer
  append raises `SerdeFailure` with kind `outOfRange`, including for
  single-byte writes. A failed `toMsgPackInto` leaves the output empty.

## 1.0.0-rc.2

- Reject empty input with `invalidSyntax` in `fromMsgPack` and
  `fromMsgPackBorrowed` even when a custom codec reads no bytes.

## 1.0.0-rc.1

- [Read and write MessagePack](docs/guide.md) with named records, maps
  and binary payloads.
- [Read consecutive messages](docs/guide.md#read-consecutive-messages)
  with a cursor and [set decode limits](docs/guide.md#bound-a-binary-payload).
- [Try the examples](examples/README.md) for map keys, borrowed fields and cursors.
