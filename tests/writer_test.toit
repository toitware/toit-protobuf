// Copyright (C) 2026 Toit contributors.
// Use of this source code is governed by a Zero-Clause BSD license that can
// be found in the tests/TESTS_LICENSE file.

import expect show *
import io
import protobuf

import .writer-test-pb

main:
  test-maps
  test-map-defaults
  test-empty-messages
  test-repeated-defaults
  test-oneof-defaults
  test-core-objects

/**
Encodes the $outer message twice: on its own, and embedded in another message.
Embedding fails if the computed size doesn't match the written bytes.
*/
encode outer/Outer -> ByteArray:
  buffer := io.Buffer
  outer.serialize (protobuf.Writer buffer)
  encoded := buffer.bytes
  expect-equals encoded.size outer.protobuf-size

  buffer = io.Buffer
  wrapper := Wrapper --outer=outer
  wrapper.serialize (protobuf.Writer buffer)
  expect-equals (#[0x0a, encoded.size] + encoded) buffer.bytes
  return encoded

decode bytes/ByteArray -> Outer:
  return Outer.deserialize (protobuf.Reader bytes)

test-maps:
  // The expected bytes were encoded with the Python library.
  expect-equals #[0x0a, 5, 0x0a, 1, 'a', 0x10, 1]
      encode (Outer --string-to-int={"a": 1})
  expect-equals #[0x12, 5, 0x08, 1, 0x12, 1, 'x']
      encode (Outer --int-to-string={1: "x"})
  expect-equals #[0x1a, 11, 0x08, 1, 0x11, 0, 0, 0, 0, 0, 0, 0xf8, 0x3f]
      encode (Outer --int-to-double={1: 1.5})
  expect-equals #[0x22, 7, 0x0a, 1, 'a', 0x12, 2, 0x08, 5]
      encode (Outer --string-to-inner={"a": Inner --a=5})
  expect-equals #[0x2a, 4, 0x08, 1, 0x10, 1]
      encode (Outer --int-to-kind={1: Kind-ONE})

test-map-defaults:
  // Default values may be omitted, but the entry itself must be there.
  expect-equals #[0x0a, 3, 0x0a, 1, 'b', 0xa0, 0x06, 7]
      encode (Outer --string-to-int={"b": 0} --after=7)
  expect-equals #[0x0a, 0, 0xa0, 0x06, 7]
      encode (Outer --string-to-int={"": 0} --after=7)
  expect-equals #[0x22, 5, 0x0a, 1, 'b', 0x12, 0, 0xa0, 0x06, 7]
      encode (Outer --string-to-inner={"b": Inner} --after=7)

test-empty-messages:
  encoded := encode (Outer --inners=[Inner --a=1, Inner, Inner --a=2] --after=7)
  expect-equals #[0x32, 2, 0x08, 1, 0x32, 0, 0x32, 2, 0x08, 2, 0xa0, 0x06, 7] encoded
  decoded := decode encoded
  expect-equals [1, 0, 2] (decoded.inners.map: it.a)

test-repeated-defaults:
  encoded := encode (Outer --strings=["a", "", "b"] --kinds=[Kind-ONE, Kind-NONE, Kind-ONE] --after=7)
  expect-equals #[0x42, 1, 'a', 0x42, 0, 0x42, 1, 'b', 0x4a, 3, 1, 0, 1, 0xa0, 0x06, 7] encoded
  decoded := decode encoded
  expect-equals ["a", "", "b"] decoded.strings
  expect-equals [Kind-ONE, Kind-NONE, Kind-ONE] decoded.kinds

test-oneof-defaults:
  test-choice #[0x08, 0] Choice.CHOICE-NUMBER: it.choice-number = 0
  test-choice #[0x12, 0] Choice.CHOICE-TEXT: it.choice-text = ""
  test-choice #[0x1a, 0] Choice.CHOICE-INNER: it.choice-inner = Inner
  test-choice #[0x20, 0] Choice.CHOICE-FLAG: it.choice-flag = false
  test-choice #[0x28, 0] Choice.CHOICE-KIND: it.choice-kind = Kind-NONE
  test-choice #[0x31, 0, 0, 0, 0, 0, 0, 0, 0] Choice.CHOICE-REAL: it.choice-real = 0.0
  test-choice #[0x3a, 0] Choice.CHOICE-DATA: it.choice-data = #[]

test-choice expected/ByteArray case/int [set]:
  choice := Choice
  set.call choice
  encoded := encode (Outer --choice=choice --after=7)
  expect-equals (#[0x3a, expected.size] + expected + #[0xa0, 0x06, 7]) encoded
  decoded := decode encoded
  expect-equals case decoded.choice.choice-oneof-case
  expect-equals 7 decoded.after

test-core-objects:
  // With the `core_objects` option the generated code uses $Duration and $Time.
  durations := [Duration --s=1, Duration.ZERO]
  buffer := io.Buffer
  writer := protobuf.Writer buffer
  writer.write-array protobuf.PROTOBUF-TYPE-MESSAGE durations --as-field=1: | value/Duration |
    protobuf.serialize-duration value writer
  expect-equals #[0x0a, 2, 0x08, 1, 0x0a, 0] buffer.bytes
  expect-equals 6 (protobuf.size-array protobuf.PROTOBUF-TYPE-MESSAGE durations --as-field=1)

  times := {1: Time.epoch --s=1}
  buffer = io.Buffer
  writer = protobuf.Writer buffer
  writer.write-map protobuf.PROTOBUF-TYPE-INT32 protobuf.PROTOBUF-TYPE-MESSAGE times --as-field=1
      : | key/int | writer.write-primitive protobuf.PROTOBUF-TYPE-INT32 key
      : | value/Time | protobuf.serialize-timestamp value writer
  expect-equals #[0x0a, 6, 0x08, 1, 0x12, 2, 0x08, 1] buffer.bytes
  expect-equals 8
      protobuf.size-map protobuf.PROTOBUF-TYPE-INT32 protobuf.PROTOBUF-TYPE-MESSAGE times --as-field=1

  // Default values in a oneof.
  buffer = io.Buffer
  protobuf.serialize-duration Duration.ZERO (protobuf.Writer buffer) --as-field=1 --write-default
  expect-equals #[0x0a, 0] buffer.bytes
  expect-equals 2 (protobuf.size-duration Duration.ZERO --as-field=1 --write-default)

  buffer = io.Buffer
  protobuf.serialize-timestamp protobuf.TIME-ZERO-EPOCH (protobuf.Writer buffer) --as-field=1 --write-default
  expect-equals #[0x0a, 0] buffer.bytes
  expect-equals 2 (protobuf.size-timestamp protobuf.TIME-ZERO-EPOCH --as-field=1 --write-default)
