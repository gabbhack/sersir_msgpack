# Contributing to Sersir MessagePack

Run [the adapter suite](https://github.com/gabbhack/sersir/blob/a4aad45076b98d400ce8cbfaeba60d3e2e2cb199/CONTRIBUTING.md#test-one-adapter).
For a change to a marker or payload, add an independent
[wire fixture](docs/wire.md).

[tests/interop.sh](tests/interop.sh) replays 144 independent fixtures
and a typed exchange on both backends. It uses `xz` and `cmp`. The suite
runs it automatically.
