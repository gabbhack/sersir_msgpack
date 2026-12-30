# Sersir MessagePack

- Use the Sersir commit in `sersir_msgpack.nimble` and the Nimony toolchain in its `CONTRIBUTING.md`. Keep the core pin in sync with `.github/workflows/ci.yml`.
- Check `docs/wire.md` before changing a marker. Add independent bytes in `tests/t*.nim` and cover typed reads, `Value`, and `skipValue` where applicable. These paths share validation and decode limits.
- Keep borrowed spans tied to the original input. Use a separate output buffer. Preserve the compile-fail checks in `tests/check.sh`.
- Update the guide, wire table, and runnable examples when behavior changes. Write in English.

From the adapter root, with the pinned core in `../sersir` and `NIMONY` set to the compiler path, run:

```sh
export SERSIR="$(cd ../sersir && pwd)"
tests/check.sh --check-only
"$SERSIR/tools/ci.sh" test .
```

The full suite runs C and native in debug and release, examples, formatting, benchmark checks, and `tests/interop.sh` (requires `xz` and `cmp`). Run `tests/pnak.sh` for packaging changes. Report any skipped checks.
