## Typed MessagePack. Import sersir_msgpack/value for schema-free documents.
from sersir import serialize, deserialize, Result, Ok, Err, SerdeError, SerdeFailure,
  ByteSpan, TextSpan, Borrowed, `[]`
from sersir_msgpack/wire import Extension, Timestamp, `[]`
from sersir_msgpack/reader import fromMsgPack, fromMsgPackBorrowed, deserialize
from sersir_msgpack/writer import toMsgPack, serialize
export serialize, deserialize, Result, Ok, Err, SerdeError, SerdeFailure, ByteSpan,
  TextSpan, Borrowed, `[]`, Extension, Timestamp, fromMsgPack, fromMsgPackBorrowed, toMsgPack
