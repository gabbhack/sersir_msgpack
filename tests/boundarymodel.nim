## Only the types are imported by the caller. The codec must be found by
## argument-dependent lookup; the complete-message decoys must not be.
import sersir

type Reading* = distinct int

proc serialize*[S: Serializer](s: var S; x: Reading) {.untyped, raises: SerdeFailure.} =
  if int(x) == 0: reject(invalidValue, "empty reading")
  s.writeInt(int64(x) - 1)

proc deserialize*[D: Deserializer](d: var D; t: typedesc[Reading]): Reading {.untyped, raises: SerdeFailure.} =
  let raw = d.readInt()
  if raw == 0: reject(invalidValue, "zero on wire")
  result = Reading(raw + 1)

proc decode*[D](d: var D; t: typedesc[Reading]): Reading = panic "captured decode"
proc decodeBorrowed*[E, D](input: openArray[E]; d: var D; t: typedesc[Reading]): Borrowed[Reading, E] =
  panic "captured decodeBorrowed"
proc encode*[S](s: var S; x: Reading): seq[byte] = panic "captured encode"

proc borrowed*(input: openArray[byte]; value: Reading): Borrowed[Reading, byte] =
  panic "captured borrowed"
proc borrowed*[E, T](input: openArray[byte]; value: Reading): Borrowed[Reading, byte] =
  panic "captured generic borrowed"
