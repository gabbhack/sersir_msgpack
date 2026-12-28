# MessagePack examples

Run from the `sersir_msgpack` repository root with Nimony 0.6.5 and the
Sersir core checked out at `../sersir`.

```sh
nimony c -r --path:src --path:../sersir/src examples/reading.nim
```

Each file runs independently. Replace `reading.nim` with any file below.
Use `n` in place of `c` for the native backend.

| Example | What it shows |
| --- | --- |
| [reading.nim](reading.nim) | Encode a reading as a map and decode the typed fields. |
| [borrowed.nim](borrowed.nim) | Forward text and binary payloads using one borrowed document. |
| [maps.nim](maps.nim) | Compare duplicate integer keys in a typed table and a `Value` tree. |
| [cursor.nim](cursor.nim) | Read consecutive messages, skipping an optional details map. |

[MessagePack guide](../docs/guide.md) · [Package overview](../README.md)
