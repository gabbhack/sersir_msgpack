import std/[assertions, syncio]
import sersir, sersir_msgpack

type
  Reading {.serde.} = object
    device: string
    temperature: int16
    battery: uint8
  BatteryStatus {.serde.} = object
    device: string
    battery: uint8

try:
  let sample = Reading(device: "attic", temperature: 19, battery: 12)
  let data = toMsgPack(sample)

  # The alert only needs two fields. The reader skips the temperature.
  let status = fromMsgPack(data, BatteryStatus)
  assert status.battery == sample.battery
  if status.battery < 20:
    echo "Low battery in ", status.device, ": ", status.battery, "%"
except SerdeFailure as failure:
  panic diagnostic(failure).message
