## One-pass prefix writer. The schema provides exact counts.
{.feature: "staticContracts".}
import std/unicode
import sersir
import sersir_msgpack/wire
import sersir/wirebits
include boundary

type MsgWriter* = object
  buf: seq[byte]
  depth: int
  pendingSome: bool
  case bound: bool
  of true: input: openArray[byte]
  else: discard

proc `=copy`(dest: var MsgWriter; src: MsgWriter) {.error.}
proc `=dup`(src: MsgWriter): MsgWriter {.error.}

func writer*(): MsgWriter = MsgWriter(bound: false)

# Keep the empty buffer and framing state in the same scope as writer().
template boundWriter(source: openArray[byte]): MsgWriter = MsgWriter(bound: true, input: source)

func word(s: var MsgWriter; n: uint64; width: int) =
  var shift = (width - 1) * 8
  while shift >= 0:
    s.buf.add byte((n shr shift) and 255)
    shift -= 8

func token(s: var MsgWriter; tag: byte) =
  s.pendingSome = false
  s.buf.add tag

func writeBool*(s: var MsgWriter; x: bool) = s.token(if x: 0xc3'u8 else: 0xc2'u8)
func writePresence*(s: var MsgWriter; present: bool) {.raises: SerdeFailure.} =
  if present: s.pendingSome = true
  elif s.pendingSome: reject(unsupportedValue, "some(nil) is ambiguous")
  else: s.token(0xc0)

func writeUInt*(s: var MsgWriter; x: uint64) =
  if x < 128: s.token(byte(x))
  elif x <= 255:
    s.token(0xcc)
    s.buf.add byte(x)
  elif x <= 65535:
    s.token(0xcd)
    s.word(x, 2)
  elif x <= 0xffffffff'u64:
    s.token(0xce)
    s.word(x, 4)
  else:
    s.token(0xcf)
    s.word(x, 8)

# Only the low width bytes are written. Complement a nonnegative
# magnitude so even low(int64) needs no out-of-range conversion.
func bits(x: int64): uint64 {.inline.} =
  if x < 0: not uint64(not x) else: uint64(x)

func writeInt*(s: var MsgWriter; x: int64) =
  if x >= 0: s.writeUInt(uint64(x))
  elif x >= -32: s.token(byte(x+256))
  elif x >= -128:
    s.token(0xd0)
    s.buf.add byte(x+256)
  elif x >= -32768:
    s.token(0xd1)
    s.word(bits(x), 2)
  elif x >= -2147483648'i64:
    s.token(0xd2)
    s.word(bits(x), 4)
  else:
    s.token(0xd3)
    s.word(bits(x), 8)

func writeFloat*[F: SomeFloat](s: var MsgWriter; x: F) =
  when F is float32:
    s.token(0xca)
    s.word(uint64(floatBits(float32(x))), 4)
  else:
    s.token(0xcb)
    s.word(floatBits(float64(x)), 8)

func size(s: var MsgWriter; n, tag8, tag16: int) {.raises: SerdeFailure.} =
  if n < 0 or uint64(n) > 0xffffffff'u64: reject(outOfRange, "length outside uint32")
  if tag8 != 0 and n < 256:
    s.token(byte(tag8))
    s.buf.add byte(n)
  elif n <= 65535:
    s.token(byte(tag16))
    s.word(uint64(n), 2)
  else:
    s.token(byte(tag16+1))
    s.word(uint64(n), 4)

func writeChars*(s: var MsgWriter; x: openArray[char]) {.raises: SerdeFailure.} =
  if validateUtf8(x) != -1: reject(invalidValue, "invalid UTF-8")
  if x.len < 32: s.token(byte(0xa0 + x.len))
  else: s.size(x.len, 0xd9, 0xda)
  for c in x: s.buf.add byte(c)

func writeString*(s: var MsgWriter; x: string) {.raises: SerdeFailure.} = s.writeChars(x)
func writeBytes*(s: var MsgWriter; x: openArray[byte]) {.raises: SerdeFailure.} =
  s.size(x.len, 0xc4, 0xc5)
  for b in x: s.buf.add b

proc serialize*(s: var MsgWriter; x: ByteSpan) {.raises: SerdeFailure.} =
  if not s.bound: reject(unsupportedValue, "ByteSpan requires a document")
  if not x.fits(s.input.len): reject(invalidValue, "span outside document")
  let input = s.input
  s.writeBytes(input.slice(x))

proc serialize*(s: var MsgWriter; x: TextSpan) {.raises: SerdeFailure.} =
  if not s.bound: reject(unsupportedValue, "TextSpan requires a document")
  if not x.fits(s.input.len): reject(invalidValue, "span outside document")
  let input = s.input
  s.writeChars(input.chars.slice(x))

func serialize*(s: var MsgWriter; x: Extension) {.raises: SerdeFailure.} =
  if x.code == -1: reject(invalidValue, "use Timestamp for type -1")
  case x.data.len
  of 1: s.token(0xd4)
  of 2: s.token(0xd5)
  of 4: s.token(0xd6)
  of 8: s.token(0xd7)
  of 16: s.token(0xd8)
  else: s.size(x.data.len, 0xc7, 0xc8)
  s.buf.add byte(bits(int64(x.code)) and 255)
  for b in x.data: s.buf.add b

func serialize*(s: var MsgWriter; x: Timestamp) {.raises: SerdeFailure.} =
  checkNanos(x.nanoseconds)
  if x.seconds >= 0 and x.seconds < (1'i64 shl 34):
    if x.nanoseconds == 0 and x.seconds <= 0xffffffff'i64:
      s.token(0xd6)
      s.buf.add 255'u8
      s.word(uint64(x.seconds), 4)
    else:
      s.token(0xd7)
      s.buf.add 255'u8
      s.word((uint64(x.nanoseconds) shl 34) or uint64(x.seconds), 8)
  else:
    s.token(0xc7)
    s.buf.add 12'u8
    s.buf.add 255'u8
    s.word(uint64(x.nanoseconds), 4)
    s.word(bits(x.seconds), 8)

func beginContainer(s: var MsgWriter; n, fixed, long: int) {.raises: SerdeFailure.} =
  if s.depth >= MaxDepth: reject(outOfRange, "container depth exceeded")
  inc s.depth
  if n >= 0 and n < 16: s.token(byte(fixed+n))
  else: s.size(n, 0, long)

func beginSeq*(s: var MsgWriter; count: int) {.raises: SerdeFailure.} = s.beginContainer(count, 0x90, 0xdc)
func writeElement*(s: var MsgWriter; index: ElementPosition) = discard
func endSeq*(s: var MsgWriter) = dec s.depth
func beginMap*(s: var MsgWriter; count: int) {.raises: SerdeFailure.} = s.beginContainer(count, 0x80, 0xde)
func writeKey*(s: var MsgWriter; index: PairPosition) = discard
func writeValue*(s: var MsgWriter; index: PairPosition) = discard
func endMap*(s: var MsgWriter) = dec s.depth
func recordMode*(s: MsgWriter): NamedLayout = NamedLayout()
func beginRecord*(s: var MsgWriter; count: int) {.raises: SerdeFailure.} = s.beginMap(count)
func writeField*(s: var MsgWriter; index: RecordPosition; name: string) {.raises: SerdeFailure.} = s.writeString(name)
func endRecord*(s: var MsgWriter) = s.endMap()

func finishWrite*(s: var MsgWriter): seq[byte] {.raises: SerdeFailure.} =
  if s.depth != 0 or s.pendingSome or s.buf.len == 0: reject(invalidValue, "incomplete message")
  result = move(s.buf)

proc toMsgPack*[T: Serializable[MsgWriter]](value: T): seq[byte] {.raises: SerdeFailure.} =
  ## Encode one complete MessagePack value. A failure raises `SerdeFailure` without returning a prefix.
  var s = writer()
  serialize(s, value)
  result = s.finishWrite()

proc toMsgPack*[T: Serializable[MsgWriter]](doc: Borrowed[T, byte]): seq[byte] {.raises: SerdeFailure.} =
  ## Resolve binary and text spans relative to the original document.
  var s = boundWriter(doc.source)
  serialize(s, doc.value)
  result = s.finishWrite()

func reuse(s: var MsgWriter; output: var seq[byte]) =
  output.setLen(0)
  swap(s.buf, output)

proc toMsgPackInto*[T: Serializable[MsgWriter]](output: var seq[byte]; value: T) {.raises: SerdeFailure.} =
  ## Replace a separate byte sequence with one message. A failed write empties the sequence.
  var s = writer()
  s.reuse(output)
  serialize(s, value)
  output = s.finishWrite()

proc toMsgPackInto*[T: Serializable[MsgWriter]](output: var seq[byte]; doc: Borrowed[T, byte])
    {.raises: SerdeFailure.} =
  ## Write borrowed text as `str` and borrowed bytes as `bin` in a separate buffer.
  var s = boundWriter(doc.source)
  s.reuse(output)
  serialize(s, doc.value)
  output = s.finishWrite()
