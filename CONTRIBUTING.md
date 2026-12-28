# Contributing to Sersir MessagePack

Run [the adapter suite](https://github.com/gabbhack/sersir/blob/9abf147d161c459f8d4909c028f3af64e46a09c5/CONTRIBUTING.md#test-one-adapter).
For a change to a marker or payload, add an independent
[wire fixture](docs/wire.md).

[tests/interop.sh](tests/interop.sh) replays 144 independent fixtures
and a typed exchange on both backends. It uses `xz` and `cmp`. The suite
runs it automatically.
