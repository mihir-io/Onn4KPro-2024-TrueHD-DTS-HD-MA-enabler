"""Check both packaged YOC decoder transitions against the local MAT build."""
from base64 import b64decode
from hashlib import sha256
from pathlib import Path
import re
import sys


def apply(script, name, original):
    body = script.split(name + "() {", 1)[1].split("<<'PATCH'\n", 1)[1].split("\nPATCH", 1)[0]
    output = bytearray(original)
    for row in body.splitlines():
        position, chunk = row.split()
        offset = int(position, 0)
        data = b64decode(chunk, validate=True)
        if offset > len(output):
            output.extend(bytes(offset - len(output)))
        output[offset:offset + len(data)] = data
    return output


def main(folder):
    script = (Path(__file__).resolve().parents[1] / "module/dts_hd.sh").read_text()
    sums = dict(re.findall(r"^(DTS_[A-Z_]+_SHA)=([0-9a-f]{64})$", script, re.M))
    candidate = (folder / "local-test/candidate.so").read_bytes()
    if sha256(candidate).hexdigest() != sums["DTS_DECODER_AUTO_SHA"]:
        raise ValueError("Built decoder does not match the expected YOC image")
    for directory, key, name in (
        ("stock", "DTS_DECODER_STOCK_SHA", "patch_yoc_dts_decoder"),
        ("generated", "DTS_PRE_MAT_SHA", "upgrade_yoc_decoder"),
    ):
        source = (folder / directory / "libamladecs.so").read_bytes()
        if sha256(source).hexdigest() != sums[key]:
            raise ValueError("Unexpected decoder in " + directory)
        if apply(script, name, source) != candidate:
            raise ValueError("Delta mismatch for " + name)
        print(name, "matches the MAT build")


if __name__ == "__main__":
    main(Path(sys.argv[1]))
