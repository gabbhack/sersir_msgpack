## Typed MessagePack. Import sersir_msgpack/value for schema-free documents.
from sersir import serialize, deserialize, diagnostic, SerdeError, SerdeFailure, DecodeLimits, DefaultDecodeLimits,
  ByteSpan, TextSpan, Borrowed, `[]`
from sersir_msgpack/wire import Extension, Timestamp, `[]`
from sersir_msgpack/reader import fromMsgPack, fromMsgPackBorrowed, deserialize
from sersir_msgpack/writer import toMsgPack, toMsgPackInto, serialize
export serialize, deserialize, diagnostic, SerdeError, SerdeFailure, DecodeLimits, DefaultDecodeLimits, ByteSpan,
  TextSpan, Borrowed, `[]`, Extension, Timestamp, fromMsgPack, fromMsgPackBorrowed, toMsgPack, toMsgPackInto
