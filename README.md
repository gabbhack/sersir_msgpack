# sersir_msgpack

**[1.0.0-rc.1](sersir_msgpack.nimble)** · [MIT](LICENSE)

[MessagePack](https://github.com/msgpack/msgpack/blob/master/spec.md) for
Sersir on **Nimony 0.6.5** (Protocol 4). Decode typed values directly from `openArray[byte]`.
No mandatory tree, I/O layer or dependency on another adapter.

## Install

With Nimony 0.6.5 (`e5cbbd77`), run in a new project directory:

```sh
echo 'requires "https://github.com/gabbhack/sersir_msgpack"' >> app.nimble
pnak fetch
```

[Pnak](https://nimony.org/tools.html#pnak) fetches both `sersir_msgpack` and the
[Sersir core](https://github.com/gabbhack/sersir) together. In an existing
project, add the dependency to its `.nimble` file instead. Refresh an existing
`pnak.nif` with `pnak pin` before `pnak fetch`.

Save the first example as `example.nim` and run `nimony c -r example.nim`.

## One model, two lifetimes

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
  discard toMsgPack(doc) # the document resolves both spans
except SerdeFailure as e: panic diagnostic(e).message
```

- `toMsgPack(x)` → `seq[byte]`.
- `fromMsgPack(bytes, T)` → `T`, independent of the input.
- `fromMsgPackBorrowed(bytes, T)` → `Borrowed[T, byte]`.
  Mix owned and borrowed fields. Spans store ranges, not references. Keep the
  input stable, the document by value and spans with their original document.
  Resolve a span immediately before use. `toMsgPack(doc.value)` cannot resolve it.

Borrowing is **experimental**. Do not retain slices in a `seq` or `ref`, or
wrap a read-only accessor in a template. See Nimony [#3575](https://github.com/nim-lang/nimony/issues/3575)
and [#3576](https://github.com/nim-lang/nimony/issues/3576). A `seq[TextSpan]`
is fine: it holds offsets, not pointers. Containers can still allocate.

Message calls return values directly. Propagate `{.raises: SerdeFailure.}`
or catch it and call `diagnostic(failure)` for an owned kind, message and path.
The adapter does not export the error kind names. For comparisons like
`diagnostic(failure).kind == trailingData`, also `import sersir/protocol`
(or `import sersir` for models). The adapter checks Protocol 4 at import.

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

`toMsgPackInto(output, value)` replaces the contents of a separate mutable
buffer. Pass the whole document for borrowed input. Keep the output distinct
from the model and its source. Consume each message before the next write.
A `SerdeFailure` leaves the output empty and reusable. Capacity can change.

## Bound untrusted input

Pass `limits` to `fromMsgPack`, `fromMsgPackBorrowed` or the incremental
`reader`. The same checks cover [skipped fields and owned trees](docs/wire.md#traversal-and-errors).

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

By default only depth is bounded (128 containers). Set finite sizes and
counts for your workload. Each limit is inclusive and zero allows none
of that resource. A negative limit gives `invalidValue`. Exceeding a limit
gives `outOfRange`. Both errors use `SerdeFailure`.

## Project a record

The [core generator](https://github.com/gabbhack/sersir/blob/580197eadac5193667cdea50666e4581585ec85a/docs/annotations.md#transparent-wrappers-and-flat-records)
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

## Choose a map representation

```nim
import std/[assertions, tables]
import sersir/maps
import sersir_msgpack

# {-2: "z"}, not {"-2": "z"}
let wire = [0x81'u8, 0xfe, 0xa1, 122]
try:
  let table = fromMsgPack(wire, Table[int, string])
  assert table.getOrDefault(-2, "") == "z"
except SerdeFailure as e: panic diagnostic(e).message
```

| Representation | Keys | Duplicates |
|---|---|---|
| Derived object | UTF-8 field names and accepted aliases | Reject repeated fields |
| `Table[K,V]` via `sersir/maps` | Homogeneous, hashable `K` with a codec | Reject equal decoded keys |
| `Value` via `sersir_msgpack/value` | Any value, including maps and arrays | Preserve order and duplicates |

The optional `Value` tree owns its data. It is not imported by the typed API.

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

## Verify

For development, check out the [pinned core](.github/workflows/ci.yml)
beside this repository and run from the adapter root:

```sh
export SERSIR=../sersir NIMONY=../nimony/bin/nimony
"$SERSIR/tools/ci.sh" test .
"$SERSIR/tools/ci.sh" bench .  # manual only, on a stable host
```

`tests/check.sh` runs `check`, both backends in debug and release, and compile-time
borrow checks. It also runs `tests/interop.sh`, which replays 144 independent fixtures and a typed
exchange on both backends using `xz` and `cmp`. No Python installation is
required. See [wire rules, limits and measurements](docs/wire.md).
