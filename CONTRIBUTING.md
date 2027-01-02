# Contributing to Sersir MessagePack

Run [the adapter suite](https://github.com/gabbhack/sersir/blob/5b3984ab14894e2879903ced3c46c3feb0b72852/CONTRIBUTING.md#test-one-adapter).
For a change to a marker or payload, add an independent
[wire fixture](docs/wire.md).

[tests/interop.sh](tests/interop.sh) replays 144 independent fixtures
and a typed exchange on both backends. It uses `xz` and `cmp`. The suite
runs it automatically.
