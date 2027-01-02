## With a one MiB heap the string fits, but the following booleans need another allocation.
import std/strutils
import sersir, sersir_msgpack

let value = (repeat("a", 294_832), default(array[96, bool]))
const complete = 294_937

try:
  if toMsgPack(value).len != complete: panic "returned a truncated message"
except SerdeFailure as failure:
  if diagnostic(failure).kind != outOfRange: panic "wrong write error"

var output: seq[byte]
try:
  toMsgPackInto(output, value)
  if output.len != complete: panic "wrote a truncated message"
except SerdeFailure as failure:
  if diagnostic(failure).kind != outOfRange: panic "wrong write error"
  if output.len != 0: panic "exposed partial output"
