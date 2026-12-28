# Contributing to Sersir MessagePack

Use Nimony 0.6.5 at `e5cbbd77` and Nim 2.4.4 `nimpretty` on Linux x86-64.
Add a regression test for behavior changes. Each [example](examples/README.md)
and every `nim` code block in the docs runs on C and native.

## Verify

Check out the [pinned core](.github/workflows/ci.yml)
beside this repository and run from the adapter root:

```sh
export SERSIR=../sersir NIMONY=../nimony/bin/nimony
"$SERSIR/tools/ci.sh" test .
"$SERSIR/tools/ci.sh" bench .  # manual only, on a stable host
```

`tests/check.sh` runs `check`, both backends in debug and release, and compile-time
borrow checks. It also runs `tests/interop.sh`, which replays 144 independent fixtures and a typed
exchange on both backends using `xz` and `cmp`. No Python installation is
required. See [wire rules, limits and measurements](docs/wire.md).
