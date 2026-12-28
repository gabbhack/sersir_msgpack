import std/[assertions, syncio, tables]
import sersir, sersir/maps, sersir_msgpack, sersir_msgpack/value

# The same integer key occurs twice, first with "A", then with "B".
let input = [0x82'u8, 7, 0xa1, 65, 7, 0xa1, 66]
try:
  discard fromMsgPack(input, Table[uint16, string])
  panic "expected a duplicate key"
except SerdeFailure as failure:
  let error = diagnostic(failure)
  assert error.kind == duplicateField
  echo "Table rejected a duplicate at ", error.path

# The optional Value tree keeps the entries in wire order.
try:
  let root = fromMsgPack(input, Value)
  case root
  of MapValue(entries):
    assert entries.len == 2
    echo "Value kept ", entries.len, " entries"
  else: panic "expected a map"
  assert toMsgPack(root) == input
except SerdeFailure as failure:
  panic diagnostic(failure).message
