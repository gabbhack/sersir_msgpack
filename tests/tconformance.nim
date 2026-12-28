import sersir/conformance
import sersir_msgpack

let wire = @[0x84'u8, 0xa2, 111, 107, 195, 164, 116, 101, 120, 116, 162, 65, 10,
  165, 105, 116, 101, 109, 115, 147, 7, 192, 11, 165, 101, 109, 112, 116, 121, 144]
checkWriter(toMsgPack, wire)
checkReader(fromMsgPack, wire, [0x91'u8], [0xc3'u8, 0xc2], [0x91'u8, 0x92, 1, 0xcc, 128])
checkRoundTrips(toMsgPack, fromMsgPack)
checkNamedReader(fromMsgPack, [0x82'u8, 161, 98, 2, 161, 97, 1], [0x82'u8, 161, 97, 1, 161, 97, 2],
  [0x81'u8, 161, 97, 1], [0x81'u8, 163, 97, 47, 126, 1])
checkSkip(fromMsgPack, [0x82'u8, 165, 101, 120, 116, 114, 97, 146, 129, 161, 107, 146, 194, 2, 192, 161, 97, 1])
let pair = @[0x81'u8, 5, 0x92, 1, 2]
checkMapWriter(toMsgPack, pair)
checkMapReader(fromMsgPack, pair, [0x82'u8, 5, 0x90, 5, 0x90])
let data = @[0xc4'u8, 3, 0, 128, 255]
checkBytesWriter(toMsgPack, data)
checkBytesReader(fromMsgPack, data)
checkNumbers(toMsgPack, fromMsgPack)
checkFieldLookup(fromMsgPack, [0x82'u8, 161, 98, 2, 163, 97, 47, 126, 1])
checkFieldSkip(fromMsgPack, [0x82'u8, 165, 101, 120, 116, 114, 97, 146, 129, 161, 107, 146, 194, 2, 192, 161, 97, 1])
let emptyWire: seq[byte] = @[]
checkKindReader(fromMsgPack, [0xc0'u8], [0xc3'u8], [42'u8], [0xa2'u8, 104, 105], [0x91'u8, 1],
  [0x81'u8, 0xa1, 97, 0xa1, 120], emptyWire)
checkKindSkip(fromMsgPack, [0x91'u8, 1])
checkKindBytes(fromMsgPack, data)
checkKindExtension(fromMsgPack, [0xd4'u8, 7, 0xaa])
