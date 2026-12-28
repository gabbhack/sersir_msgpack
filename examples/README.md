# MessagePack examples

## Diagnose conflicting map keys

Run [maps.nim](maps.nim) in a [MessagePack project](../docs/guide.md).
Two sensors claim channel 7. A table rejects the duplicate, but a `Value`
tree can recover both labels in their original order.

<!-- example: maps.nim -->

```sh
nimony c -r maps.nim
```

```text
Duplicate channel at /1/key
Lobby
Roof
```

## Device readings and alerts

| File | What to try |
| --- | --- |
| [reading.nim](reading.nim) | Read just the fields needed for a low battery alert. |
| [cursor.nim](cursor.nim) | Check device status and skip an optional details map. |
| [borrowed.nim](borrowed.nim) | Forward samples from one device without copying them into a new model. |
