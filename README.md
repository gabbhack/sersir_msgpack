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

Set up [Nimony and Pnak](https://github.com/gabbhack/sersir/blob/9abf147d161c459f8d4909c028f3af64e46a09c5/docs/compiler.md),
then fetch MessagePack in a new directory.

```sh
echo 'requires "https://github.com/gabbhack/sersir_msgpack"' >> app.nimble
pnak fetch
```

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
adds more.

## Go further

- [Choose between a record, a table and a tree](docs/guide.md#choose-a-map-representation)
- [Process a batch](docs/recipes.md) · [Read consecutive messages](examples/cursor.nim) · [Set limits](docs/guide.md#bound-a-binary-payload)
- [Wire format](docs/wire.md) · [Write a codec](https://github.com/gabbhack/sersir/blob/9abf147d161c459f8d4909c028f3af64e46a09c5/docs/codecs.md) · [Contributing](CONTRIBUTING.md)

[1.0.0-rc.1](CHANGELOG.md) · [Protocol 4](sersir_msgpack.nimble) · [MIT](LICENSE)
