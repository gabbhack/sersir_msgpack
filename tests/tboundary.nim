import std/assertions
import sersir_msgpack, checkcalls
from sersir_msgpack/reader import MsgReader
from sersir/protocol import invalidSyntax, trailingData, invalidValue
from boundarymodel import Reading

# A custom codec returning a default cannot turn an empty slice into a message.
type NoRead = object
proc deserialize*(d: var MsgReader; t: typedesc[NoRead]): NoRead {.raises: SerdeFailure.} = NoRead()
let empty: seq[byte] = @[]
assert rejected(fromMsgPack(empty, NoRead)).kind == invalidSyntax
assert rejected(fromMsgPackBorrowed(empty, NoRead)).kind == invalidSyntax

let input = [7'u8]
assert int(must(fromMsgPack(input, Reading))) == 8
assert must(toMsgPack(Reading(8))) == input
assert rejected(fromMsgPack([0xc1'u8], Reading)).kind == invalidSyntax
assert rejected(fromMsgPack([7'u8, 8], Reading)).kind == trailingData
assert rejected(fromMsgPackBorrowed([7'u8, 8], Reading)).kind == trailingData
try:
  let doc = fromMsgPackBorrowed(input, Reading)
  assert int(doc.value) == 8 and toMsgPack(doc) == input
except SerdeFailure as failure: panic diagnostic(failure).message

let read = rejected(fromMsgPack([0x92'u8, 7, 0], seq[Reading]))
assert read.kind == invalidValue and read.path == "/1" and read.message == "zero on wire"
let write = rejected(toMsgPack(@[Reading(8), Reading(0)]))
assert write.kind == invalidValue and write.path == "/1" and write.message == "empty reading"
