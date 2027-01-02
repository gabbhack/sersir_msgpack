# Changelog

## 1.0.0-rc.2

- Reject empty input with `invalidSyntax` in `fromMsgPack` and
  `fromMsgPackBorrowed` even when a custom codec reads no bytes.

## 1.0.0-rc.1

- [Read and write MessagePack](docs/guide.md) with named records, maps
  and binary payloads.
- [Read consecutive messages](docs/guide.md#read-consecutive-messages)
  with a cursor and [set decode limits](docs/guide.md#bound-a-binary-payload).
- [Try the examples](examples/README.md) for map keys, borrowed fields and cursors.
