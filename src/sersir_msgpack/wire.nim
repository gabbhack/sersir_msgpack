## MessagePack-specific primitives. Integers and lengths are big-endian.
import sersir

type
  Extension* = object
    ## Opaque data. The signed type code -1 is reserved for Timestamp.
    code*: int8
    data*: seq[byte]
  Timestamp* = object
    ## Seconds since the Unix epoch plus 0..999999999 nanoseconds.
    seconds*: int64
    nanoseconds*: uint32

const MaxDepth* = 128

func chars*(data: openArray[byte]): openArray[char] {.readonlyView, establishesBorrow.} =
  # Nimony has no byte -> char slice conversion. Both elements are one byte;
  # borrow exactly the original range, never take the address of an empty view.
  if data.len == 0: return "".toOpenArray()
  result = toOpenArray(cast[ptr UncheckedArray[char]](addr data[0]), 0, data.len-1)

proc `[]`*[T](doc: Borrowed[T, byte]; text: TextSpan): openArray[char] {.readonlyView.} =
  ## TextSpan is relative to the same input as a binary ByteSpan.
  result = doc.source.chars.slice(text)

proc checkNanos*(ns: uint32) {.raises: SerdeFailure.} =
  if ns >= 1000000000'u32: reject(invalidValue, "invalid timestamp nanoseconds")
