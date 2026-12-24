## MessagePack-specific primitives. Integers and lengths are big-endian.
{.feature: "staticContracts".}
import sersir
import sersir/binary
export binary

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

func checkNanos*(ns: uint32) {.raises: SerdeFailure.} =
  if ns >= 1000000000'u32: reject(invalidValue, "invalid timestamp nanoseconds")
