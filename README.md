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

Use [Nimony 0.6.5](https://github.com/nim-lang/nimony/commit/e5cbbd7794d574cfa4be22057ba1f9c851d80b74) on Linux x86-64.
[Pnak](https://nimony.org/tools.html#pnak) fetches the matching [Sersir core](https://github.com/gabbhack/sersir) for you.
Until 1.0 reaches `main`, run these commands in a new directory.

```sh
echo 'requires "https://github.com/gabbhack/sersir_msgpack#release/1.0-work"' >> app.nimble
pnak fetch
```

Once 1.0 is on `main`, use this in a new project instead.

```sh
echo 'requires "https://github.com/gabbhack/sersir_msgpack"' >> app.nimble
pnak fetch
```

In an existing project, replace the previous requirement. If you have a
`pnak.nif` lockfile, run `pnak pin` before `pnak fetch`.

## Read a product from a cache

Store an inventory snapshot and look up how many items are left.
Save this as `example.nim` and run `nimony c -r example.nim`.

```nim
import std/syncio
import sersir, sersir_msgpack

type Product {.serde.} = object
  sku: string
  stock: uint16

try:
  let cached = toMsgPack(Product(sku: "A17", stock: 3))
  let item = fromMsgPack(cached, Product)
  echo item.sku, " has ", item.stock, " units left"
except SerdeFailure as failure:
  let err = diagnostic(failure)
  echo err.path, ": ", err.message
```

Output: `A17 has 3 units left`

MessagePack stores `sku` and `stock` by name. A client can
[read just the fields it needs](examples/reading.nim) even if the producer
adds more. Use `string` for UTF-8 text and `seq[byte]` for binary payloads.

## Go further

- [Choose between a record, a table and a tree](docs/guide.md#choose-a-map-representation)
- [Process a batch](docs/recipes.md) · [Read consecutive messages](examples/cursor.nim) · [Set limits](docs/guide.md#decode-limits)
- [Wire format](docs/wire.md) · [Write a codec](https://github.com/gabbhack/sersir/blob/96204f2361a50448ca4532f968c076cedda4f55a/docs/codecs.md) · [Contributing](CONTRIBUTING.md)

[1.0.0-rc.1](CHANGELOG.md) · [Protocol 4](sersir_msgpack.nimble) · [MIT](LICENSE)
