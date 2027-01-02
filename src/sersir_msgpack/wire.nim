## MessagePack-specific primitives. Integers and lengths are big-endian.
{.feature: "staticContracts".}
import sersir
import sersir/binary
export binary

type
  Extension* = ## An opaque extension with a signed type code. Use `Timestamp` for -1.
    object
      code*: int8
      data*: seq[byte]
  Timestamp* = ## Seconds since the Unix epoch plus 0..999999999 nanoseconds.
    object
      seconds*: int64
      nanoseconds*: uint32

const MaxDepth* = 128
  ## Maximum number of open arrays, maps and records on both reads and writes.

func checkNanos*(ns: uint32) {.raises: SerdeFailure.} =
  ## Reject a fractional second outside the timestamp range.
  if ns >= 1000000000'u32: reject(invalidValue, "invalid timestamp nanoseconds")
