<h1 align="center">
  <img src="assets/logo.svg" width="112" height="112" alt=""><br>
  Sersir MessagePack
</h1>

<p align="center">Read and write named binary records in Nimony, with native byte strings, maps and timestamps.</p>
<p align="center">
  <a href="docs/guide.md">Get started</a> ·
  <a href="examples/README.md">Examples</a> ·
  <a href="https://gabbhack.github.io/sersir/msgpack/">Documentation</a> ·
  <a href="https://gabbhack.github.io/sersir/api/sersir_msgpack.html">API</a> ·
  <a href="llms.txt">llms.txt</a>
</p>

## Install

[Pnak](https://nimony.org/tools.html#pnak) installs the matching [Sersir core](https://github.com/gabbhack/sersir) with the adapter.
Use [Nimony 0.6.5](https://github.com/nim-lang/nimony/commit/e5cbbd7794d574cfa4be22057ba1f9c851d80b74) on Linux x86-64. In a new directory, run

```sh
echo 'requires "https://github.com/gabbhack/sersir_msgpack"' >> app.nimble
pnak fetch
```

To try the 1.0 candidate before it reaches `main`, append `#release/1.0-work`
to the URL inside the quotes. If the project has a `pnak.nif` lockfile,
refresh it with `pnak pin` before `pnak fetch`.

## Try MessagePack

Send a typed record as a three-entry map, then read it back from the byte slice.
Save this as `example.nim` and run `nimony c -r example.nim`.

```nim
import std/syncio
import sersir, sersir_msgpack

type Reading {.serde.} = object
  channel: uint16
  delta: int16
  label: string

let row = Reading(channel: 7, delta: -2, label: "OK")
try:
  let wire = toMsgPack(row)
  let copy = fromMsgPack(wire, Reading)
  echo copy.label, " (", wire.len, " bytes)"
except SerdeFailure as failure:
  let e = diagnostic(failure)
  echo e.path, ": ", e.message
```

Output: `OK (26 bytes)`

The first byte is `0x83`, a map of three pairs. Use `seq[byte]` for binary payloads and `string` for UTF-8 text.

## Go further

- [Borrowed fields](examples/borrowed.nim) · [Map keys and duplicates](examples/maps.nim) · [Multiple messages](examples/cursor.nim)
- [Recipes](docs/recipes.md) · [Wire format](docs/wire.md) · [Decode limits](docs/guide.md#decode-limits)
- [Write a codec](https://github.com/gabbhack/sersir/blob/6b1db1d52961f87d4263f279b19a931cc18e9d8e/docs/codecs.md) · [Contributing](CONTRIBUTING.md)

[1.0.0-rc.1](CHANGELOG.md) · [Protocol 4](sersir_msgpack.nimble) · [MIT](LICENSE)
