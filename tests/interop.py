"""Independent bidirectional check. Optional dependency: Python msgpack."""
import math
import lzma
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

import msgpack

root = Path(__file__).resolve().parents[1]
core = Path(os.environ.get("SERSIR", root.parent / "sersir")).resolve()
compiler = Path(shutil.which(os.environ.get("NIMONY", "nimony"))).resolve()
fixtures = [None, False, True, 0.0, -0.0, math.inf, -math.inf, math.nan, 0.625,
            "✈\0Мир", {1: [False, {"": 0}], -2: b"\x00", "mixed": 0}]
for power in [0, 5, 7, 8, 15, 16, 31, 32, 63, 64]:
    for sign in (-1, 1):
        fixtures.extend(n for n in range(sign * 2**power - 1, sign * 2**power + 2)
                        if -(2**63) <= n < 2**64)
for n in [0, 1, 2, 3, 4, 8, 15, 16, 31, 32, 255, 256, 65535, 65536]:
    fixtures.extend(["a" * n, b"\xc1" * n, msgpack.ExtType(127, b"\x03" * n)])
for n in [0, 15, 16, 65535, 65536]:
    fixtures.extend([[None] * n, dict.fromkeys(range(n), True)])
for sec in [-(2**63), -1, 0, 1, 2**32-1, 2**32, 2**34-1, 2**34, 2**63-1]:
    for ns in [0, 1, 999999999]:
        fixtures.append(msgpack.Timestamp(sec, ns))
event = dict(time=msgpack.Timestamp(-7, 999999999), id=2**64-1, name="✈\0Мир",
             raw=b"\x00\xc1\xff", extra=msgpack.ExtType(35, b"\x80\x00"), rates=[0.25, -1.5])
packed = msgpack.packb(fixtures, use_bin_type=True)
reference = root / "tests/fixtures"
event_input = msgpack.packb(dict(reversed(list(event.items()))), use_bin_type=True)
event_output = msgpack.packb(event, use_bin_type=True, use_single_float=True)
if sys.argv[1:] == ["--write-fixtures"]:
    reference.mkdir(exist_ok=True)
    (reference / "python.msgpack.xz").write_bytes(lzma.compress(packed))
    (reference / "event.msgpack").write_bytes(event_input)
    (reference / "expected.msgpack").write_bytes(event_output)
assert lzma.decompress((reference / "python.msgpack.xz").read_bytes()) == packed
assert (reference / "event.msgpack").read_bytes() == event_input
assert (reference / "expected.msgpack").read_bytes() == event_output
for backend in ("c", "n"):
    with tempfile.TemporaryDirectory() as work:
        temp = Path(work)
        (temp / "python.msgpack").write_bytes(packed)
        (temp / "event.msgpack").write_bytes(event_input)
        subprocess.run([compiler, "--silentMake", backend, "-r", "-d:release",
                        f"--path:{root/'src'}", f"--path:{core/'src'}", f"--nimcache:{temp/'cache'}",
                        root / "tests/interop.nim"], cwd=temp, check=True)
        assert (temp / "returned.msgpack").read_bytes() == packed, "dynamic value mismatch"
        message = (temp / "nimony.msgpack").read_bytes()
        assert msgpack.unpackb(message, raw=False) == event, "typed message mismatch"
        assert message == event_output
        print(backend, msgpack.__version__, len(fixtures), "cases,", len(packed), "bytes + typed exchange OK")
