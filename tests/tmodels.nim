import checkcalls
import std/[assertions, opt, tables]
import sersir, sersir/maps
import sersir_msgpack

type
  Outcome[T] {.serde.} = object
    case
    of Ready: data: T
    of Empty: discard
  Base {.serde.} = object of RootObj
    id {.aliases("old", "a/b~").}: uint8
  Event[T] {.serde.} = object of Base
    v: Outcome[T]
    note {.defaultValue: "hello".}: string
let raw = @[0x82'u8, 0xa1, 118, 0x81, 0xa5, 82, 101, 97, 100, 121, 0x81, 0xa4, 100, 97, 116, 97, 42,
  0xa3, 111, 108, 100, 1]
try:
  let event = fromMsgPack(raw, Event[int])
  assert event.id == 1 and event.note == "hello"
  case event.v
  of Ready(v): assert v == 42
  else: assert false
  let normalized = must(toMsgPack(event))
  assert normalized[0] == 0x83 and normalized[1] == 0xa2
  discard must(fromMsgPack(normalized, Event[int]))
except SerdeFailure as failure: panic diagnostic(failure).message
let duplicate = @[0x82'u8, 0xa2, 105, 100, 7, 0xa4, 97, 47, 98, 126, 9]
let err = rejected(fromMsgPack(duplicate, Event[int]))
assert err.kind == duplicateField and err.path == "/a~1b~0"
let missing = rejected(fromMsgPack([0x80'u8], Event[int]))
assert missing.kind == missingField and missing.path == "/id"

type Packet {.serde.} = object
  x: int
# Ignore one nested value with non-string keys, raw binary, ext, time, floats and nil.
let extra = @[0x82'u8, 0xa1, 121, 0x82, 0x91, 0xc2, 0xc4, 1, 0xc1,
    0xd4, 4, 0, 0x94, 0xd6, 255, 1, 2, 3, 4, 0xc0, 0xca, 0, 0, 0, 0, 0xff, 0xa1, 120, 7]
assert must(fromMsgPack(extra, Packet)).x == 7
let badKey = rejected(fromMsgPack([0x81'u8, 0, 0], Packet))
assert badKey.kind == wrongType
let bad = rejected(fromMsgPack([0x81'u8, 0xa1, 121, 0xa1, 255], Packet))
assert bad.kind == invalidSyntax and bad.path == "/y"

type Plain {.denyUnknownFields.} = object
  x: int
deriveSerde(Plain)
assert rejected(fromMsgPack(extra, Plain)).kind == unknownField
assert must(toMsgPack(Plain(x: 1))) == @[0x81'u8, 161, 120, 1]

let stringKeys = rejected(fromMsgPack([0x82'u8, 161, 97, 1, 161, 97, 2], Table[string, int]))
assert stringKeys.kind == duplicateField and stringKeys.path == "/a"
let dupKeys = rejected(fromMsgPack([0x82'u8, 7, 1, 0xcc, 7, 2], Table[int, int]))
assert dupKeys.kind == duplicateField and dupKeys.path == "/1/key"
let badVal = rejected(fromMsgPack([0x81'u8, 1, 0x91, 0xc2], Table[uint, seq[int]]))
assert badVal.path == "/0/value/0" and badVal.kind == wrongType
let boolKeys = [0x81'u8, 0xc3, 0x81, 0xa1, 120, 7]
try:
  let v = fromMsgPack(boolKeys, Table[bool, Packet])
  assert v.getOrDefault(true).x == 7 and must(toMsgPack(v)) == @boolKeys
except SerdeFailure as failure: panic diagnostic(failure).message

type
  Open = object
    x: int
  Strict {.serde(denyUnknownFields).} = object
    x: int
deriveDeserialize(Open)
assert must(fromMsgPack(extra, Open)).x == 7
let denied = rejected(fromMsgPack(extra, Strict))
assert denied.kind == unknownField and denied.path == "/y"
assert rejected(fromMsgPack([0x81'u8, 0xa1, 121, 0xa1, 255], Open)).kind == invalidSyntax

# {"id": [1], "old": 2}: both spellings address one excluded field.
type Excluded {.denyUnknownFields.} = object
  id {.skipDeserializing, aliases("old").}: int
deriveDeserialize(Excluded)
let twice = [0x82'u8, 0xa2, 105, 100, 0x91, 1, 0xa3, 111, 108, 100, 2]
let skipped = rejected(fromMsgPack(twice, Excluded))
assert skipped.kind == duplicateField and skipped.path == "/old"
