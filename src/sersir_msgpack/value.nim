## Opt-in owned tree. Maps keep arbitrary keys, order and duplicates.
import sersir
import sersir_msgpack/[wire, reader, writer]

type Value* = object
  case
  of NilValue: discard
  of BoolValue: flag*: bool
  of IntValue: signed*: int64
  of UIntValue: unsigned*: uint64
  of Float32Value: single*: float32
  of Float64Value: double*: float64
  of StringValue: text*: string
  of BinaryValue: data*: seq[byte]
  of ExtValue: extension*: Extension
  of TimeValue: timestamp*: Timestamp
  of ArrayValue: items*: seq[Value]
  of MapValue: pairs*: seq[(Value, Value)]

proc serialize*(s: var MsgWriter; x: Value) {.raises: SerdeFailure.} =
  case x
  of NilValue(): s.writePresence(false)
  of BoolValue(v): s.writeBool(v)
  of IntValue(v): s.writeInt(v)
  of UIntValue(v): s.writeUInt(v)
  of Float32Value(v): s.writeFloat(v)
  of Float64Value(v): s.writeFloat(v)
  of StringValue(v): s.writeString(v)
  of BinaryValue(v): s.writeBytes(v)
  of ExtValue(v): serialize(s, v)
  of TimeValue(v): serialize(s, v)
  of ArrayValue(xs):
    s.beginSeq(xs.len)
    for i, v in xs:
      atPath($i):
        s.writeElement(i)
        serialize(s, v)
    s.endSeq()
  of MapValue(entries):
    s.beginMap(entries.len)
    for i, pair in entries:
      atPath($i):
        atPath("key"):
          s.writeKey(i)
          serialize(s, pair[0])
        atPath("value"):
          s.writeValue(i)
          serialize(s, pair[1])
    s.endMap()

proc deserialize*(d: var MsgReader; t: typedesc[Value]): Value {.raises: SerdeFailure.} =
  case d.peekKind()
  of mpNil:
    discard d.readPresence()
    result = NilValue()
  of mpBool: result = BoolValue(flag: d.readBool())
  of mpSigned: result = IntValue(signed: d.readInt())
  of mpUnsigned: result = UIntValue(unsigned: d.readUInt())
  of mpFloat32: result = Float32Value(single: d.readFloat(float32))
  of mpFloat64: result = Float64Value(double: d.readFloat(float64))
  of mpString: result = StringValue(text: d.readString())
  of mpBinary: result = BinaryValue(data: d.readBytes())
  of mpExt:
    let ext = d.extHeader()
    if ext.code == -1: result = TimeValue(timestamp: d.timestampBody(ext.size))
    else: result = ExtValue(extension: d.extBody(ext.code, ext.size))
  of mpArray:
    let n = d.openSeq()
    var xs: seq[Value] = @[]
    for i in 0 ..< n:
      atPath($i): xs.add deserialize(d, Value)
    d.closeSeq()
    result = ArrayValue(items: move(xs))
  of mpMap:
    let n = d.openMap()
    var entries: seq[(Value, Value)] = @[]
    for i in 0 ..< n:
      atPath($i):
        var key, item: Value
        atPath("key"): key = deserialize(d, Value)
        atPath("value"): item = deserialize(d, Value)
        entries.add (move(key), move(item))
    d.closeMap()
    result = MapValue(pairs: move(entries))
