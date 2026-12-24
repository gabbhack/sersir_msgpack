## A generic codec must see the native byte representation on both paths.
import sersir, sersir_msgpack, checkcalls, std/assertions
type Payload = distinct seq[byte]
proc serialize*[S: Serializer](s: var S; x: Payload) {.raises: SerdeFailure.} = serialize(s, seq[byte](x))
proc deserialize*[D: Deserializer](r: var D; t: typedesc[Payload]): Payload {.raises: SerdeFailure.} = Payload(
    deserialize(r, seq[byte]))
let bs = @[1'u8, 2, 3]
let buf = must(toMsgPack(bs))
assert must(toMsgPack(Payload(bs))) == buf
assert seq[byte](must(fromMsgPack(buf, Payload))) == bs
