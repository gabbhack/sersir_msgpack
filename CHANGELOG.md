# 1.0.0-rc.1 · Protocol 4

- Add [the MessagePack guide](docs/guide.md), [llms.txt](llms.txt) and
  [runnable examples](examples/README.md) for binary records, borrowed
  fields, map keys and consecutive messages.
- Fall back to ordinary text validation for non-ASCII key hints. End record
  iteration at or beyond the declared width.

- Require Sersir Protocol 4 (`NamedLayout`, `NamedField`, single `nextMatchedField`).
  Upgrade the core and adapter together.
- Split exact MessagePack marker probing (`peekMsgKind: MsgKind`, used by `skipValue`
  and `sersir_msgpack/value`) from protocol `KindReader.peekKind: ValueKind`
  (`vkNumber`, `vkBytes`, `vkExtension`, reserved `0xc1` -> `invalidSyntax`).
- Eliminate heap string allocations for silently skipped unknown keys in
  `nextMatchedField` (`0` allocations on `Row` and `Empty`) and add bounded `fixstr`
  expected-key hint fast path.
- Adopt shared `sersir/binary.takeBytes` length-check helper while keeping MessagePack
  cursor, budgets, big-endian decoding and extensions separate.
- Add standalone Pnak verification (`tests/pnak.sh`, `tests/installed.nim`) and
  pinned CI step.

# Historical pre-1.0 · Protocol 3 (superseded)

- Require Sersir Protocol 3. Upgrade the core and adapter together. Live
  cursors and writers are move-only. The wire representation is unchanged.
- Keep integer widths explicit and route dynamic arrays through the
  sequence codec. Map order, arbitrary keys and duplicate keys are preserved.

# Historical 1.0.0-rc · Protocol 2 (superseded)

- Add an MIT license and a Pnak manifest that pulls in Sersir.

# 0.6 (unreleased) · Buffer reuse

- Add `toMsgPackInto` for repeated writes to one buffer, including complete
  borrowed documents. A failed write leaves the destination empty.
- Initialize the message cursor in place after checking input limits.

# 0.5 (unreleased) · Decode limits

- Accept `DecodeLimits` for typed, borrowed, incremental and tree reads.
  Check container counts, total entries and byte lengths before allocation.
  Skipping fields shares the same budget.
- Use `sersir/binary` to resolve borrowed UTF-8 text. Update the core checkout
  with this adapter. Protocol 2 and wire bytes are unchanged.

# 0.4c (unreleased) · Record layouts

- Verify core `transparent` and `flatten` with independent wire fixtures,
  malformed input, diagnostic paths and zero-copy spans. No adapter API or
  protocol change.
- Test recursive transparent options in owned and borrowed MessagePack.
  Accept null and reject a non-null token with `unsupportedValue`, even
  with unrelated `consumesPresence` overloads in scope.
- Cover inherited recursive wrappers and flattened value records with
  `ref object` bases.

# 0.4b (unreleased) · Protocol 2

- **Breaking:** `fromMsgPack`, `fromMsgPackBorrowed` and both `toMsgPack` overloads return values directly and raise `SerdeFailure`.
  No `Result`, `Ok` or `Err` exports. Use `diagnostic(failure)` for an owned
  error.
- Require Protocol 2 at import. Model overloads cannot replace complete
  message calls. Custom codecs still work.
- Wire format, storage and borrowing rules are unchanged.

# 0.2 (unreleased)

- Use Sersir 0.2, protocol 1. No changes to MessagePack wire encodings or ownership.
- Both registration styles skip unknown keys by default. To reject extras,
  use `{.serde(denyUnknownFields).}` or `{.denyUnknownFields.}` on the
  type passed to `deriveSerde` or `deriveDeserialize`.
- Check public imports, strict and permissive models, conformance, documentation
  and borrowed-read allocation counts in CI.
