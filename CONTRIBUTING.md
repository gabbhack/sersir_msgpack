# Contributing to Sersir MessagePack

Run [the adapter suite](https://github.com/gabbhack/sersir/blob/64c126ab8d16b4ae1adf5ace8e842cd4d8725036/CONTRIBUTING.md#test-one-adapter).
For a change to a marker or payload, add an independent
[wire fixture](docs/wire.md).

[tests/interop.sh](tests/interop.sh) replays 144 independent fixtures
and a typed exchange on both backends. It uses `xz` and `cmp`. The suite
runs it automatically.
