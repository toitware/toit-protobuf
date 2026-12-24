// Copyright (C) 2026 Toit contributors.
// Use of this source code is governed by a Zero-Clause BSD license that can
// be found in the tests/TESTS_LICENSE file.

import expect show *
import protobuf

// All valid messages in this test were encoded with the Python library.

main:
  test-skip-unknown-fields
  test-map-defaults
  test-map-unknown-field
  test-fixed32
  test-sint64
  test-padded-varint
  test-malformed

/** Reads the int32 field 100, and skips everything else. */
read-after bytes/ByteArray -> int:
  result := 0
  reader := protobuf.Reader bytes
  reader.read-message:
    reader.read-field 100:
      result = reader.read-primitive protobuf.PROTOBUF-TYPE-INT32
  return result

test-skip-unknown-fields:
  // A varint.
  expect-equals 7 (read-after #[0xa0, 0x01, 0xac, 0x02, 0xa0, 0x06, 0x07])
  // A fixed64.
  expect-equals 7 (read-after #[0xa9, 0x01, 0, 0, 0, 0, 0, 0, 0, 0x80, 0xa0, 0x06, 0x07])
  // A fixed32.
  expect-equals 7 (read-after #[0xb5, 0x01, 5, 0, 0, 0, 0xa0, 0x06, 0x07])
  // A string.
  expect-equals 7 (read-after #[0xba, 0x01, 5, 'h', 'e', 'l', 'l', 'o', 0xa0, 0x06, 0x07])

read-map bytes/ByteArray key-type/int value-type/int -> Map:
  result := {:}
  reader := protobuf.Reader bytes
  reader.read-message:
    reader.read-field 1:
      reader.read-map result
          : reader.read-primitive key-type
          : reader.read-primitive value-type
  return result

test-map-defaults:
  STRING ::= protobuf.PROTOBUF-TYPE-STRING
  INT32 ::= protobuf.PROTOBUF-TYPE-INT32
  DOUBLE ::= protobuf.PROTOBUF-TYPE-DOUBLE

  // Python writes keys and values that have the default value.
  map := read-map #[0x0a, 5, 0x0a, 1, 'b', 0x10, 0, 0x0a, 4, 0x0a, 0, 0x10, 3] STRING INT32
  expect-structural-equals {"b": 0, "": 3} map

  // Other libraries, including this one, don't.
  map = read-map #[0x0a, 3, 0x0a, 1, 'b', 0x0a, 2, 0x10, 3] STRING INT32
  expect-structural-equals {"b": 0, "": 3} map
  map = read-map #[0x0a, 3, 0x12, 1, 'x', 0x0a, 2, 0x08, 1, 0x0a, 0] INT32 STRING
  expect-structural-equals {0: "", 1: ""} map
  map = read-map #[0x0a, 2, 0x08, 1] INT32 DOUBLE
  expect-structural-equals {1: 0.0} map

  // The value may come before the key.
  map = read-map #[0x0a, 5, 0x10, 4, 0x0a, 1, 'b'] STRING INT32
  expect-structural-equals {"b": 4} map

  // A map with messages.
  messages := {:}
  reader := protobuf.Reader #[0x0a, 3, 0x0a, 1, 'b', 0x0a, 7, 0x0a, 1, 'c', 0x12, 2, 0x08, 5]
  reader.read-message:
    reader.read-field 1:
      reader.read-map messages
          : reader.read-primitive STRING
          :
            field := 0
            reader.read-message:
              reader.read-field 1:
                field = reader.read-primitive INT32
            field
  expect-structural-equals {"b": 0, "c": 5} messages

test-map-unknown-field:
  map := read-map #[0x0a, 7, 0x0a, 1, 'a', 0x18, 9, 0x10, 1]
      protobuf.PROTOBUF-TYPE-STRING
      protobuf.PROTOBUF-TYPE-INT32
  expect-structural-equals {"a": 1} map

read-one bytes/ByteArray type/int -> any:
  result := null
  reader := protobuf.Reader bytes
  reader.read-message:
    reader.read-field 1:
      result = reader.read-primitive type
  return result

test-fixed32:
  bytes := #[0x0d, 0xfe, 0xff, 0xff, 0xff]
  expect-equals 0xffff_fffe (read-one bytes protobuf.PROTOBUF-TYPE-FIXED32)
  expect-equals -2 (read-one bytes protobuf.PROTOBUF-TYPE-SFIXED32)

test-sint64:
  SINT64 ::= protobuf.PROTOBUF-TYPE-SINT64
  expect-equals 0x4000_0000_0000_0000
      read-one #[0x08, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x01] SINT64
  expect-equals int.MIN
      read-one #[0x08, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x01] SINT64
  expect-equals int.MAX
      read-one #[0x08, 0xfe, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x01] SINT64
  expect-equals -1 (read-one #[0x08, 0x01] SINT64)

test-padded-varint:
  // Some encoders reserve a fixed number of bytes for a length.
  expect-equals "ab"
      read-one #[0x0a, 0x82, 0x80, 0x00, 'a', 'b'] protobuf.PROTOBUF-TYPE-STRING

test-malformed:
  // The length of an unknown field is -1.
  expect-throw "OUT_OF_BOUNDS":
    read-after #[0x0a, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x01]
  // The length of an unknown field is too big.
  expect-throw "OUT_OF_BOUNDS": read-after #[0x0a, 5, 1]
  // The length of a map entry is too big.
  expect-throw "OUT_OF_BOUNDS":
    read-map #[0x0a, 9, 0x0a, 1, 'a', 0x10, 1] protobuf.PROTOBUF-TYPE-STRING protobuf.PROTOBUF-TYPE-INT32
