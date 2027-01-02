## Checked reader over a stable byte slice. No input-sized scratch buffer.
{.feature: "staticContracts".}
import sersir
import sersir/keys
import sersir_msgpack/wire
import sersir/wirebits
include boundary

type
  InputView = object
    bytes: openArray[byte]
    budget: DecodeLimits
  MsgReader* = ## A non-copyable cursor over stable input with one shared decode budget.
    object
      view: InputView
      pos, depth: int
      records: array[MaxDepth, int]
      lend: bool
  MsgKind* = ## Marker families distinguish integer signs and floating-point widths.
    enum
      mpNil, mpBool, mpUnsigned, mpSigned, mpFloat32, mpFloat64,
      mpString, mpBinary, mpExt, mpArray, mpMap

proc `=copy`(dest: var MsgReader; src: MsgReader) {.error.}
proc `=dup`(src: MsgReader): MsgReader {.error.}

# Validate the view, not the mutable cursor. An inner template block would
# end the lifetime of an input literal before the cursor's first read.
func checkedInput(input: openArray[byte]; limits: DecodeLimits): InputView {.raises: SerdeFailure.} =
  limits.checkLimits()
  if input.len > limits.maxInputBytes: reject(outOfRange, "input byte limit exceeded")
  result = InputView(bytes: input, budget: limits)

template reader*(input: openArray[byte]): MsgReader =
  ## Read owned values with the default limits. Use `fromMsgPackBorrowed` for spans.
  MsgReader(view: InputView(bytes: input, budget: DefaultDecodeLimits))

template reader*(input: openArray[byte]; limits: DecodeLimits): MsgReader =
  ## Share one budget across consecutive MessagePack values, including those skipped by the cursor.
  MsgReader(view: checkedInput(input, limits))

func position*(d: MsgReader): int =
  ## Return the byte offset of the next unread marker or payload.
  d.pos

func peek(d: MsgReader): byte {.raises: SerdeFailure.} =
  if d.pos < 0 or d.pos >= d.view.bytes.len: reject(invalidSyntax, "truncated MessagePack")
  result = d.view.bytes[d.pos]
  if result == 0xc1: reject(invalidSyntax, "reserved MessagePack marker")

func peekMsgKind*(d: MsgReader): MsgKind {.raises: SerdeFailure.} =
  ## Inspect the exact MessagePack marker class without consuming it. Only markers reserve 0xc1.
  case d.peek()
  of 0..127, 0xcc..0xcf: result = mpUnsigned
  of 0xe0..0xff, 0xd0..0xd3: result = mpSigned
  of 0x80..0x8f, 0xde, 0xdf: result = mpMap
  of 0x90..0x9f, 0xdc, 0xdd: result = mpArray
  of 0xa0..0xbf, 0xd9..0xdb: result = mpString
  of 0xc0: result = mpNil
  of 0xc2, 0xc3: result = mpBool
  of 0xc4..0xc6: result = mpBinary
  of 0xca: result = mpFloat32
  of 0xcb: result = mpFloat64
  else: result = mpExt

func peekKind*(d: var MsgReader): ValueKind {.raises: SerdeFailure.} =
  ## Protocol `KindReader` lookahead without consuming the next marker.
  case d.peekMsgKind()
  of mpNil: result = vkNull
  of mpBool: result = vkBool
  of mpUnsigned, mpSigned, mpFloat32, mpFloat64: result = vkNumber
  of mpString: result = vkString
  of mpBinary: result = vkBytes
  of mpArray: result = vkArray
  of mpMap: result = vkObject
  of mpExt: result = vkExtension

func tag(d: var MsgReader): byte {.raises: SerdeFailure.} =
  result = d.peek()
  inc d.pos

func word(d: var MsgReader; width: int): uint64 {.raises: SerdeFailure.} =
  let start = d.pos
  if start < 0 or width < 0 or width > d.view.bytes.len - start: reject(invalidSyntax, "truncated number")
  let stop = start + width
  if stop > d.view.bytes.len: reject(invalidSyntax, "truncated number")
  result = 0
  for i in start ..< stop:
    result = (result shl 8) or uint64(d.view.bytes[i])
  d.pos = stop

func length(d: var MsgReader; width: int): int {.raises: SerdeFailure.} =
  let n = d.word(width)
  if n > uint64(high(int)): reject(outOfRange, "length outside int")
  result = int(n)

func readPresence*(d: var MsgReader): bool {.raises: SerdeFailure.} =
  ## Consume nil for an absent option. Leave a present value for its codec.
  result = d.peek() != 0xc0
  if not result: inc d.pos

func readBool*(d: var MsgReader): bool {.raises: SerdeFailure.} =
  ## Read a true or false marker.
  case d.tag()
  of 0xc2: result = false
  of 0xc3: result = true
  else: reject(wrongType, "expected bool")

func signedWord(d: var MsgReader; width: int): int64 {.raises: SerdeFailure.} =
  # The most negative 64-bit integer has no positive int64 magnitude.
  let x = d.word(width)
  if width == 8:
    if x > uint64(high(int64)): return not int64(not x)
    return int64(x)
  let modulus = 1'i64 shl (width * 8)
  let n = int64(x)
  result = if n >= modulus div 2: n - modulus else: n

func integer[I: int64|uint64](d: var MsgReader; t: typedesc[I]): I {.raises: SerdeFailure.} =
  let m = d.tag()
  var x = 0'i64
  case m
  of 0..127: return I(m)
  of 0xcc..0xcf:
    let n = d.word(1 shl (int(m) - 0xcc))
    when I is int64:
      if n > uint64(high(int64)): reject(outOfRange, "integer outside int64")
    return I(n)
  of 0xe0..0xff: x = int64(m) - 256
  of 0xd0..0xd3: x = d.signedWord(1 shl (int(m) - 0xd0))
  else: reject(wrongType, "expected integer")
  when I is uint64:
    if x < 0: reject(outOfRange, "negative unsigned integer")
  result = I(x)

func readUInt*(d: var MsgReader): uint64 {.raises: SerdeFailure.} =
  ## Read a nonnegative integer from either integer family.
  d.integer(uint64)

func readInt*(d: var MsgReader): int64 {.raises: SerdeFailure.} =
  ## Read an integer representable as `int64`.
  d.integer(int64)

func readFloat*[F: SomeFloat](d: var MsgReader; t: typedesc[F]): F {.raises: SerdeFailure.} =
  ## Read either float width and reject finite overflow when narrowing.
  case d.tag()
  of 0xca: result = F(fromBits(uint32(d.word(4))))
  of 0xcb:
    let n = fromBits(d.word(8))
    when F is float32:
      const limit = 3.4028234663852886e38
      if (n > limit and n < Inf) or (n < -limit and n > NegInf):
        reject(outOfRange, "number outside float32")
    result = F(n)
  else: reject(wrongType, "expected float")

func take(d: var MsgReader; n: int): ByteSpan {.raises: SerdeFailure.} =
  if n > d.view.budget.maxBinaryBytes: reject(outOfRange, "binary byte limit exceeded")
  result = takeBytes(d.view.bytes, d.pos, n)

func binary(d: var MsgReader): ByteSpan {.raises: SerdeFailure.} =
  let m = d.tag()
  if m < 0xc4 or m > 0xc6: reject(wrongType, "expected binary")
  let n = d.length(1 shl (int(m)-0xc4))
  result = d.take(n)

proc text(d: var MsgReader): TextSpan {.raises: SerdeFailure.} =
  let m = d.tag()
  var n = 0
  case m
  of 0xa0..0xbf: n = int(m)-0xa0
  of 0xd9..0xdb: n = d.length(1 shl (int(m)-0xd9))
  else: reject(wrongType, "expected UTF-8 string")
  if n > d.view.budget.maxStringBytes: reject(outOfRange, "string byte limit exceeded")
  result = takeUtf8(d.view.bytes, d.pos, n)

func readByteSpan*(d: var MsgReader): ByteSpan {.raises: SerdeFailure.} =
  ## Return the binary payload range while reading a borrowed document.
  if not d.lend: reject(unsupportedValue, "ByteSpan requires fromMsgPackBorrowed")
  result = d.binary()

proc readTextSpan*(d: var MsgReader): TextSpan {.raises: SerdeFailure.} =
  ## Return a validated UTF-8 range while reading a borrowed document.
  if not d.lend: reject(unsupportedValue, "TextSpan requires fromMsgPackBorrowed")
  result = d.text()

proc readBytes*(d: var MsgReader): seq[byte] {.raises: SerdeFailure.} =
  ## Copy one binary payload into an owned sequence.
  let part = d.binary()
  result = @(d.view.bytes.slice(part))

proc readString*(d: var MsgReader): string {.raises: SerdeFailure.} =
  ## Validate and copy one UTF-8 string.
  let part = d.text()
  result = ""
  result.add d.view.bytes.chars.slice(part)

proc applyBytes*[R](d: var MsgReader;
    consume: proc (data: openArray[byte]): R {.raises: SerdeFailure.}): R {.raises: SerdeFailure.} =
  ## Pass a binary payload to a callback without copying.
  let part = d.binary()
  result = consume(d.view.bytes.slice(part))

proc applyChars*[R](d: var MsgReader;
    consume: proc (data: openArray[char]): R {.raises: SerdeFailure.}): R {.raises: SerdeFailure.} =
  ## Pass a validated UTF-8 string to a callback without copying.
  let part = d.text()
  result = consume(d.view.bytes.chars.slice(part))

type ContainerKind = enum elements, pairsOfValues, recordFields

func currentSlot(d: MsgReader): int {.inline, raises: SerdeFailure,
    ensures: result >= 0 and result < MaxDepth.} =
  if d.depth <= 0 or d.depth > MaxDepth: reject(invalidValue, "outside container")
  result = d.depth - 1

func container(d: var MsgReader; kind: ContainerKind): int {.raises: SerdeFailure.} =
  let fixed = if kind == elements: 0x90 else: 0x80
  let long = if kind == elements: 0xdc else: 0xde
  let m = int(d.tag())
  if m >= fixed and m < fixed+16: result = m-fixed
  elif m == long: result = d.length(2)
  elif m == long+1: result = d.length(4)
  elif kind == elements: reject(wrongType, "expected array")
  else: reject(wrongType, "expected map")
  if d.depth >= min(MaxDepth, d.view.budget.maxDepth): reject(outOfRange, "container depth exceeded")
  if result > d.view.budget.maxItems or result > d.view.budget.maxTotalItems:
    reject(outOfRange, "container item limit exceeded")
  # At least one marker byte per child, even for nil and empty strings.
  let remaining = d.view.bytes.len - d.pos
  let capacity = if kind == elements: remaining else: remaining div 2
  if result > capacity: reject(invalidSyntax, "truncated container")
  d.view.budget.maxTotalItems -= result
  inc d.depth
  d.records[d.currentSlot()] = if kind == recordFields: result else: -1

func closeContainer(d: var MsgReader) {.inline, raises: SerdeFailure.} =
  d.records[d.currentSlot()] = -1
  dec d.depth

func openSeq*(d: var MsgReader): ContainerSize {.raises: SerdeFailure.} =
  ## Read an array header and account for its elements.
  ExactCount(length: d.container(elements))

func nextElement*(d: var MsgReader; index: ElementPosition; count: ContainerSize): bool {.inline,
    raises: SerdeFailure.} =
  ## Test the next zero-based array position against its declared length.
  if int(index) < 0: reject(invalidValue, "negative element position")
  result = int(index) < count.exactSize()

func closeSeq*(d: var MsgReader) {.raises: SerdeFailure.} =
  ## Leave an array after reading all its elements.
  d.closeContainer()

func openMap*(d: var MsgReader): ContainerSize {.raises: SerdeFailure.} =
  ## Read a map header and account for its pairs.
  ExactCount(length: d.container(pairsOfValues))

func nextKey*(d: var MsgReader; index: PairPosition; count: ContainerSize): bool {.raises: SerdeFailure.} =
  ## Test the next zero-based pair position against the declared count.
  if int(index) < 0: reject(invalidValue, "negative pair position")
  result = int(index) < count.exactSize()

func nextValue*(d: var MsgReader; index: PairPosition) =
  ## A map value follows its key with no separator.
  discard

func closeMap*(d: var MsgReader) {.raises: SerdeFailure.} =
  ## Leave a map after reading its pairs.
  d.closeContainer()

func recordMode*(d: MsgReader): NamedLayout =
  ## Decode records as maps with UTF-8 field names.
  NamedLayout()

func openRecord*(d: var MsgReader) {.raises: SerdeFailure.} =
  ## Begin a record and remember its declared field count.
  discard d.container(recordFields)

func hasField(d: MsgReader; index: RecordPosition): bool {.inline, raises: SerdeFailure.} =
  let n = d.records[d.currentSlot()]
  if n < 0: reject(invalidValue, "outside record")
  if int(index) < 0: reject(invalidValue, "negative record position")
  result = int(index) < n

proc nextField*(d: var MsgReader; index: RecordPosition; count: int): NamedField {.raises: SerdeFailure.} =
  ## Read the next field name or report the end of the record.
  if not d.hasField(index): return NameEnd()
  result = ByName(name: d.readString())

func ownedKey(chars: openArray[char]): string =
  result = ""
  result.add chars

func expectedMsgKey(d: var MsgReader; names: openArray[string]; hint: SpellingHint): bool {.inline,
    raises: SerdeFailure.} =
  when defined(sersirNoKeyHint):
    return false
  else:
    # Only plain ASCII keys carry hints. Match fixstr (1..31 bytes) directly
    # without re-running UTF-8 validation; fall back for str8/16/32 or misses.
    if not hint.found or names.len == 0 or d.pos < 0 or d.pos >= d.view.bytes.len: return false
    let i = checkedSpelling(hint.id, names.len)
    let n = names[i].len
    if n < 1 or n > 31: return false
    if d.view.bytes[d.pos] != byte(0xa0 + n): return false
    if n > d.view.bytes.len - d.pos - 1: return false
    if d.view.bytes.chars.toOpenArray(d.pos + 1, d.pos + n) == names[i].toOpenArray() and canHint(names[i]):
      if n > d.view.budget.maxStringBytes: reject(outOfRange, "string byte limit exceeded")
      d.pos += 1 + n
      return true
    result = false

proc nextMatchedField*(d: var MsgReader; index: RecordPosition; names: openArray[string]; expected: SpellingHint;
    plan: openArray[KeyPlanEntry]; canSkip: bool): MatchedField {.raises: SerdeFailure.} =
  ## Match the next key against the schema and optionally skip an unknown value.
  if not d.hasField(index): return MatchEnd()
  if d.expectedMsgKey(names, expected):
    return MatchHit(spelling: expected.id)
  let part = d.text()
  if names.len != 0:
    let hit = matchKey(d.view.bytes.chars.slice(part), names, plan)
    if hit.found: return MatchHit(spelling: hit.id)
  if canSkip:
    atPath(ownedKey(d.view.bytes.chars.slice(part))): d.skipValue()
    return MatchSkipped()
  result = MatchUnknown(name: ownedKey(d.view.bytes.chars.slice(part)))

func closeRecord*(d: var MsgReader) {.raises: SerdeFailure.} =
  ## Leave a record after processing all fields.
  d.closeContainer()

func extHeader*(d: var MsgReader): tuple[code: int8; size: int] {.raises: SerdeFailure.} =
  ## Consume an extension header and check that its payload fits the input and budget.
  let m = d.tag()
  var n = 0
  case m
  of 0xd4..0xd8: n = 1 shl (int(m)-0xd4)
  of 0xc7..0xc9: n = d.length(1 shl (int(m)-0xc7))
  else: reject(wrongType, "expected extension")
  if n > d.view.budget.maxBinaryBytes: reject(outOfRange, "extension byte limit exceeded")
  let code = int8(d.signedWord(1))
  if n > d.view.bytes.len-d.pos: reject(invalidSyntax, "truncated extension")
  result = (code: code, size: n)

func timestampBody*(d: var MsgReader; n: int): Timestamp {.raises: SerdeFailure.} =
  ## Read and validate the payload of a type -1 extension.
  case n
  of 4: result = Timestamp(seconds: int64(d.word(4)))
  of 8:
    let x = d.word(8)
    result = Timestamp(seconds: int64(x and 0x3ffffffff'u64), nanoseconds: uint32(x shr 34))
  of 12:
    let ns = uint32(d.word(4))
    result = Timestamp(seconds: d.signedWord(8), nanoseconds: ns)
  else: reject(invalidValue, "bad timestamp size")
  checkNanos(result.nanoseconds)

proc extBody*(d: var MsgReader; code: int8; n: int): Extension {.raises: SerdeFailure.} =
  ## Copy the opaque payload following an extension header.
  let part = d.take(n)
  result = Extension(code: code, data: @(d.view.bytes.slice(part)))

proc deserialize*(d: var MsgReader; t: typedesc[Extension]): Extension {.raises: SerdeFailure.} =
  ## Read an opaque extension. Use `Timestamp` for type -1.
  let ext = d.extHeader()
  if ext.code == -1: reject(wrongType, "use Timestamp for type -1")
  result = d.extBody(ext.code, ext.size)

func deserialize*(d: var MsgReader; t: typedesc[Timestamp]): Timestamp {.raises: SerdeFailure.} =
  ## Read a MessagePack timestamp in its 32-, 64- or 96-bit form.
  let ext = d.extHeader()
  if ext.code != -1: reject(wrongType, "expected timestamp")
  result = d.timestampBody(ext.size)

proc skipValue*(d: var MsgReader) {.raises: SerdeFailure.} =
  ## Consume one complete value, including arbitrary map keys. No tree or copy.
  case d.peekMsgKind()
  of mpNil, mpBool: inc d.pos
  of mpSigned: discard d.readInt()
  of mpUnsigned: discard d.readUInt()
  of mpFloat32, mpFloat64: discard d.readFloat(float64)
  of mpString: discard d.text()
  of mpBinary: discard d.binary()
  of mpExt:
    let ext = d.extHeader()
    if ext.code == -1: discard d.timestampBody(ext.size)
    else: discard d.take(ext.size)
  of mpArray:
    let n = d.openSeq().exactSize()
    for i in 0 ..< n: d.skipValue()
    d.closeSeq()
  of mpMap:
    let n = d.openMap().exactSize()
    for i in 0 ..< n:
      d.skipValue()
      d.skipValue()
    d.closeMap()

func finishRead*(d: var MsgReader) {.raises: SerdeFailure.} =
  ## Require at least one byte consumed, no open containers and no trailing data.
  if d.depth != 0: reject(invalidSyntax, "unfinished container")
  if d.pos != d.view.bytes.len: reject(trailingData, "trailing MessagePack data")
  if d.pos == 0: reject(invalidSyntax, "empty MessagePack input")

proc fromMsgPack*[T: Deserializable[MsgReader]](input: openArray[byte]; t: typedesc[T];
    limits = DefaultDecodeLimits): T {.raises: SerdeFailure.} =
  ## Decode one complete value. All returned strings and sequences are owned.
  var d = reader(input, limits)
  let value = deserialize(d, T)
  d.finishRead()
  result = ensureMove(value)

# Select the library constructor before introducing the model's overloads.
type Wrap[T] = proc(input: openArray[byte]; value: sink T): Borrowed[T, byte] {.nimcall.}
func document[T](): Wrap[T] {.inline.} = sersir.borrowed[byte, T]

proc fromMsgPackBorrowed*[T: Deserializable[MsgReader]](input: openArray[byte]; t: typedesc[T];
    limits = DefaultDecodeLimits): Borrowed[T,
    byte] {.raises: SerdeFailure.} =
  ## Keep a single borrow of the input, even for nested text and binary fields.
  ## A plain `reader` does not enable span reads, even with `sersir.decodeBorrowed`.
  # Construct in the adapter, not in the caller's default(T) scope.
  var d = reader(input, limits)
  d.lend = true
  let value = deserialize(d, T)
  d.finishRead()
  result = document[T]()(input, ensureMove(value))
