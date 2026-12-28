# MessagePack examples

Copy [reading.nim](reading.nim) into an empty directory. With
[Nimony 0.6.5](https://github.com/nim-lang/nimony/commit/e5cbbd7794d574cfa4be22057ba1f9c851d80b74)
and Pnak on your path, run the following there.

```sh
echo 'requires "https://github.com/gabbhack/sersir_msgpack#release/1.0-work"' >> app.nimble
pnak fetch
nimony c -r reading.nim
```

Each file runs on its own. Copy another example into the same directory
and replace `reading.nim` in the last command. Use `nimony n -r` for the
native backend. See [installation](../README.md#install) once 1.0 is on `main`.

| Example | What you'll do |
| --- | --- |
| [reading.nim](reading.nim) | Read just the fields needed for a low battery alert. |
| [cursor.nim](cursor.nim) | Check device status and skip an optional details map. |
| [maps.nim](maps.nim) | Report both sensor names when two sensors claim the same channel. |
| [borrowed.nim](borrowed.nim) | Forward samples from one device without copying them into a new model. |

[MessagePack guide](../docs/guide.md) · [Recipes](../docs/recipes.md) · [Wire format](../docs/wire.md)
