# MessagePack recipes

Each block is a complete program. After [installing the adapter](../README.md#install),
save one as `example.nim` and run `nimony c -r example.nim`.

## Read owned and borrowed fields

Use text and byte spans when the result lives only as long as the input.

```nim
import std/assertions
import sersir
import sersir_msgpack

type Packet[T, B] {.serde.} = object
  name: T
  raw: B
let packet = Packet[string, seq[byte]](name: "Ada", raw: @[0'u8, 255])
try:
  let bytes = toMsgPack(packet)
  let row = fromMsgPack(bytes, Packet[string, seq[byte]])
  assert row.name == "Ada" and row.raw == packet.raw
  let doc = fromMsgPackBorrowed(bytes, Packet[TextSpan, ByteSpan])
  assert doc[doc.value.name] == "Ada"
  assert doc[doc.value.raw] == [0'u8, 255]
  assert toMsgPack(doc) == bytes
except SerdeFailure as e: panic diagnostic(e).message
```

Pass the whole borrowed document to the writer so it can resolve each span.
See the [guide](guide.md) for lifetimes and restrictions.

## Reuse output storage

```nim
import std/assertions
import sersir_msgpack

var output = newSeqOfCap[byte](128)
try:
  for n in 1..3:
    toMsgPackInto(output, n)
    assert output == toMsgPack(n)
except SerdeFailure as failure: panic diagnostic(failure).message
```

Consume each message before the next write. Keep the output separate from
the source. A failed write leaves the buffer empty and ready for reuse.

## Bound untrusted input

This policy limits the entire message, including unknown fields.

```nim
import std/assertions
import sersir_msgpack

let policy = DecodeLimits(maxDepth: 8, maxItems: 100, maxTotalItems: 500,
    maxStringBytes: 256, maxBinaryBytes: 4096, maxInputBytes: 16384)
try:
  let names = fromMsgPack([0x91'u8, 0xa2, 72, 105], seq[string], limits = policy)
  assert names == @["Hi"]
except SerdeFailure as failure: panic diagnostic(failure).message
```

## Project a record

The [core generator](https://github.com/gabbhack/sersir/blob/1af58709c8e24ef4d0960bd42b8b9769557897ef/docs/annotations.md#transparent-wrappers-and-flat-records)
exposes `id` directly. Neither `header` nor `value` adds a key, path
segment or level of nesting. Borrowed fields still point into the input.

```nim
import sersir, sersir_msgpack, std/assertions
type
  Id {.serde(transparent).} = object
    value: int
  Header {.serde(flattenable).} = object
    id: Id
  Row {.serde.} = object
    header {.flatten.}: Header
let row = Row(header: Header(id: Id(value: 7)))
try:
  let wire = @[0x81'u8, 0xa2, 105, 100, 7]
  assert toMsgPack(row) == wire
  assert fromMsgPack(wire, Row).header.id.value == 7
except SerdeFailure as failure:
  panic diagnostic(failure).message
```

## Read maps with non-string keys

Use a typed table if keys are unique and have a single known type.

```nim
import std/[assertions, tables]
import sersir/maps
import sersir_msgpack

# Decode an integer key directly from the map.
let wire = [0x81'u8, 0xfe, 0xa1, 122]
try:
  let table = fromMsgPack(wire, Table[int, string])
  assert table.getOrDefault(-2, "") == "z"
except SerdeFailure as e: panic diagnostic(e).message
```

Use the optional `Value` tree for structured keys or duplicate entries.
It preserves each pair in order. The typed API loads this module only
when explicitly imported.

```nim
import std/assertions
import sersir_msgpack
import sersir_msgpack/value

# Two entries with the same array key: [1] -> true, [1] -> nil.
let wire = [0x82'u8, 0x91, 1, 0xc3, 0x91, 1, 0xc0]
try:
  let root = fromMsgPack(wire, Value)
  case root
  of MapValue(pairs): assert pairs.len == 2
  else: assert false
except SerdeFailure as e: panic diagnostic(e).message
```
