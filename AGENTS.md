# Sersir MessagePack

This Nimony adapter encodes Sersir models as MessagePack. The public API
is in `src/sersir_msgpack.nim`. Under `src/sersir_msgpack/`, `wire.nim`
defines extensions and timestamps. `reader.nim` and `writer.nim` handle
markers and typed values. `value.nim` handles schema-free documents.

- Use the core SHA in `sersir_msgpack.nimble` and its pinned Nimony toolchain. Follow [CONTRIBUTING.md](CONTRIBUTING.md) for setup.
- Check `docs/wire.md` before changing a marker. Add independent bytes in `tests/t*.nim` and cover typed reads, `Value`, and `skipValue` where applicable. These paths share validation and decode limits.
- Keep borrowed spans tied to the original input. Use a separate output buffer. Preserve the compile-fail checks in `tests/check.sh`.
- Update the guide, wire table, and runnable examples when behavior changes. Write in English.

## Verify

Run from the adapter root with the pinned core in `../sersir` and `NIMONY` set to the compiler path.

```sh
export SERSIR="$(cd ../sersir && pwd)"
tests/check.sh --check-only  # Quick check
"$SERSIR/tools/ci.sh" test .  # Full suite
```

The full suite runs C and native in debug and release, examples, formatting, benchmark checks, and `tests/interop.sh` (requires `xz` and `cmp`). For packaging changes, commit locally before running `tests/pnak.sh`. Report any skipped checks.

## Release

1. Bump `version` in `sersir_msgpack.nimble`. Update `README.md` and `CHANGELOG.md`. Pin the same frozen Sersir SHA in the manifest, `.github/workflows/ci.yml` and any pinned documentation links.
2. Run `tests/pnak.sh` on the committed adapter with the pinned core checked out locally and available on GitHub. Follow **Release verification** in the core repository’s `CONTRIBUTING.md`. Confirm that `SERSIR_MSGPACK_SHA` in the verified candidate manifest matches this adapter commit.
3. Create a new `v<version>` tag on the verified commit, push it and publish a GitHub Release from that tag. Publish all four Sersir packages together with their changelogs. Mark release candidates as prereleases.
