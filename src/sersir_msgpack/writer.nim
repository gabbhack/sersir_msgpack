## One-pass prefix writer. The schema provides exact counts.
{.feature: "staticContracts".}
import std/unicode
import sersir
import sersir_msgpack/wire
import sersir/wirebits
include boundary

type MsgWriter* = ## A non-copyable writer for one or more MessagePack values.
  object
    buf: seq[byte]
    depth: int
    pendingSome: bool
    case bound: bool
    of true: input: openArray[byte]
    else: discard

proc `=copy`(dest: var MsgWriter; src: MsgWriter) {.error.}
proc `=dup`(src: MsgWriter): MsgWriter {.error.}

func writer*(): MsgWriter =
  ## Start a writer for owned data.
  MsgWriter(bound: false)

# Keep the empty buffer and framing state in the same scope as writer().
template boundWriter(source: openArray[byte]): MsgWriter = MsgWriter(bound: true, input: source)

func put(s: var MsgWriter; b: byte) {.inline, raises: SerdeFailure.} =
  let before = s.buf.len
  s.buf.add b
  if s.buf.len == before: reject(outOfRange, "cannot grow MessagePack buffer")

func word(s: var MsgWriter; n: uint64; width: int) {.raises: SerdeFailure.} =
  var shift = (width - 1) * 8
  while shift >= 0:
    s.put byte((n shr shift) and 255)
    shift -= 8

func token(s: var MsgWriter; tag: byte) {.raises: SerdeFailure.} =
  s.pendingSome = false
  s.put tag

func writeBool*(s: var MsgWriter; x: bool) {.raises: SerdeFailure.} =
  ## Write a true or false marker.
  s.token(if x: 0xc3'u8 else: 0xc2'u8)

func writePresence*(s: var MsgWriter; present: bool) {.raises: SerdeFailure.} =
  ## Write nil for absence and reject an ambiguous present nil.
  if present: s.pendingSome = true
  elif s.pendingSome: reject(unsupportedValue, "some(nil) is ambiguous")
  else: s.token(0xc0)

func writeUInt*(s: var MsgWriter; x: uint64) {.raises: SerdeFailure.} =
  ## Write an unsigned integer in its shortest form.
  if x < 128: s.token(byte(x))
  elif x <= 255:
    s.token(0xcc)
    s.put byte(x)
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

func writeInt*(s: var MsgWriter; x: int64) {.raises: SerdeFailure.} =
  ## Write a signed integer in its shortest form.
  if x >= 0: s.writeUInt(uint64(x))
  elif x >= -32: s.token(byte(x+256))
  elif x >= -128:
    s.token(0xd0)
    s.put byte(x+256)
  elif x >= -32768:
    s.token(0xd1)
    s.word(bits(x), 2)
  elif x >= -2147483648'i64:
    s.token(0xd2)
    s.word(bits(x), 4)
  else:
    s.token(0xd3)
    s.word(bits(x), 8)

func writeFloat*[F: SomeFloat](s: var MsgWriter; x: F) {.raises: SerdeFailure.} =
  ## Preserve the floating-point width and IEEE 754 bits.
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
    s.put byte(n)
  elif n <= 65535:
    s.token(byte(tag16))
    s.word(uint64(n), 2)
  else:
    s.token(byte(tag16+1))
    s.word(uint64(n), 4)

func payload[T: byte | char](s: var MsgWriter; data: openArray[T]) {.raises: SerdeFailure.} =
  if data.len == 0: return
  let start = s.buf.len
  if data.len > MaxContainerLen - start: reject(outOfRange, "message too long")
  s.buf.growUnsafe(start + data.len)
  if start >= s.buf.len or data.len > s.buf.len - start: reject(outOfRange, "cannot grow MessagePack buffer")
  copyMem(addr s.buf[start], addr data[0], data.len)

func writeUtf8(s: var MsgWriter; x: openArray[char]) {.raises: SerdeFailure.} =
  if x.len < 32: s.token(byte(0xa0 + x.len))
  else: s.size(x.len, 0xd9, 0xda)
  s.payload(x)

func writeChars*(s: var MsgWriter; x: openArray[char]) {.raises: SerdeFailure.} =
  ## Validate UTF-8 and write the slice as a string.
  if validateUtf8(x) != -1: reject(invalidValue, "invalid UTF-8")
  s.writeUtf8(x)

func writeString*(s: var MsgWriter; x: string) {.raises: SerdeFailure.} =
  ## Write a validated MessagePack string.
  s.writeChars(x)

func writeBytes*(s: var MsgWriter; x: openArray[byte]) {.raises: SerdeFailure.} =
  ## Write a binary payload with its byte count.
  s.size(x.len, 0xc4, 0xc5)
  s.payload(x)

proc serialize*(s: var MsgWriter; x: ByteSpan) {.raises: SerdeFailure.} =
  ## Write a checked binary range from the bound document.
  if not s.bound: reject(unsupportedValue, "ByteSpan requires a document")
  if not x.fits(s.input.len): reject(invalidValue, "span outside document")
  let input = s.input
  s.writeBytes(input.slice(x))

proc serialize*(s: var MsgWriter; x: TextSpan) {.raises: SerdeFailure.} =
  ## Write a checked UTF-8 range from the bound document.
  if not s.bound: reject(unsupportedValue, "TextSpan requires a document")
  if not x.fits(s.input.len): reject(invalidValue, "span outside document")
  let input = s.input
  s.writeChars(input.chars.slice(x))

func serialize*(s: var MsgWriter; x: Extension) {.raises: SerdeFailure.} =
  ## Write an opaque extension with a type code other than -1.
  if x.code == -1: reject(invalidValue, "use Timestamp for type -1")
  case x.data.len
  of 1: s.token(0xd4)
  of 2: s.token(0xd5)
  of 4: s.token(0xd6)
  of 8: s.token(0xd7)
  of 16: s.token(0xd8)
  else: s.size(x.data.len, 0xc7, 0xc8)
  s.put byte(bits(int64(x.code)) and 255)
  s.payload(x.data)

func serialize*(s: var MsgWriter; x: Timestamp) {.raises: SerdeFailure.} =
  ## Validate nanoseconds and select the shortest lossless timestamp layout.
  checkNanos(x.nanoseconds)
  if x.seconds >= 0 and x.seconds < (1'i64 shl 34):
    if x.nanoseconds == 0 and x.seconds <= 0xffffffff'i64:
      s.token(0xd6)
      s.put 255'u8
      s.word(uint64(x.seconds), 4)
    else:
      s.token(0xd7)
      s.put 255'u8
      s.word((uint64(x.nanoseconds) shl 34) or uint64(x.seconds), 8)
  else:
    s.token(0xc7)
    s.put 12'u8
    s.put 255'u8
    s.word(uint64(x.nanoseconds), 4)
    s.word(bits(x.seconds), 8)

func beginContainer(s: var MsgWriter; n, fixed, long: int) {.raises: SerdeFailure.} =
  if n < 0: reject(invalidValue, "negative item count")
  if s.depth >= MaxDepth: reject(outOfRange, "container depth exceeded")
  if n < 16: s.token(byte(fixed+n))
  else: s.size(n, 0, long)
  inc s.depth

func endContainer(s: var MsgWriter) {.inline, raises: SerdeFailure.} =
  if s.depth <= 0: reject(invalidValue, "outside container")
  dec s.depth

func beginSeq*(s: var MsgWriter; count: int) {.raises: SerdeFailure.} =
  ## Write an array header for exactly `count` elements.
  s.beginContainer(count, 0x90, 0xdc)

func writeElement*(s: var MsgWriter; index: ElementPosition) =
  ## Array elements have no separator.
  discard

func endSeq*(s: var MsgWriter) {.raises: SerdeFailure.} =
  ## Leave an array after emitting its elements.
  s.endContainer()

func beginMap*(s: var MsgWriter; count: int) {.raises: SerdeFailure.} =
  ## Write a map header for exactly `count` key-value pairs.
  s.beginContainer(count, 0x80, 0xde)

func writeKey*(s: var MsgWriter; index: PairPosition) =
  ## Map entries have no separator.
  discard

func writeValue*(s: var MsgWriter; index: PairPosition) =
  ## A map value follows its key with no separator.
  discard

func endMap*(s: var MsgWriter) {.raises: SerdeFailure.} =
  ## Leave a map after emitting its pairs.
  s.endContainer()

func recordMode*(s: MsgWriter): NamedLayout =
  ## Encode records as maps with UTF-8 field names.
  NamedLayout()

func beginRecord*(s: var MsgWriter; count: int) {.raises: SerdeFailure.} =
  ## Begin a map with the exact number of emitted fields.
  s.beginMap(count)

func writeField*(s: var MsgWriter; index: RecordPosition; name: string) {.raises: SerdeFailure.} =
  ## Validate and write a dynamic field name.
  s.writeString(name)

template keyCheck(name: static[string]; witness: typed): int {.plugin: "keycheck".}

# Passing the unused index by value keeps writer selection ahead of index evaluation.
func appendKey[P: RecordPosition](s: var MsgWriter; index: P; name: string; knownUtf8: bool) {.inline,
    raises: SerdeFailure.} =
  if knownUtf8: s.writeUtf8(name)
  else: s.writeString(name)

template writeStaticField*[P: RecordPosition](s: var MsgWriter; index: P; name: static[string]) =
  ## Validate a field literal at compile time. Reject invalid names only when written.
  appendKey(s, index, name, keyCheck(name, (P, )) == -1)

func endRecord*(s: var MsgWriter) {.raises: SerdeFailure.} =
  ## Leave a record after emitting its fields.
  s.endContainer()

func finishWrite*(s: var MsgWriter): seq[byte] {.raises: SerdeFailure.} =
  ## Transfer the buffer after checking for incomplete values and open containers.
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

template withBuffer(s: var MsgWriter; output: var seq[byte]; body: void) =
  output.setLen(0)
  swap(s.buf, output)
  try:
    body
    output = s.finishWrite()
  except SerdeFailure as failure:
    s.buf.setLen(0)
    swap(s.buf, output)
    raise failure

proc toMsgPackInto*[T: Serializable[MsgWriter]](output: var seq[byte]; value: T) {.raises: SerdeFailure.} =
  ## Replace a separate byte sequence with one message. A failed write retains an empty buffer.
  var s = writer()
  withBuffer(s, output): serialize(s, value)

proc toMsgPackInto*[T: Serializable[MsgWriter]](output: var seq[byte]; doc: Borrowed[T, byte])
    {.raises: SerdeFailure.} =
  ## Write borrowed text as `str` and borrowed bytes as `bin` in a separate buffer.
  var s = boundWriter(doc.source)
  withBuffer(s, output): serialize(s, doc.value)
