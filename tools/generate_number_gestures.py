"""Generate Android GestureStore v1 and the matching on-screen stroke guide."""

import argparse
import io
import json
import math
from pathlib import Path
import struct

ROOT = Path(__file__).resolve().parents[1]
RESOURCE = ROOT / "android/app/src/main/res/raw/gestures"
GUIDE = ROOT / "assets/gestures/numbers.json"

# shortcut: fixed single-stroke templates, extend with captured handwriting for wider writing styles.
SHAPES = {
    "digit_0": [(50 + 30 * math.cos(a), 50 + 43 * math.sin(a)) for a in [math.radians(-90 + i * 12) for i in range(31)]],
    "digit_1": [(35, 23), (51, 7), (51, 93)],
    "digit_2": [(20, 25), (25, 12), (40, 7), (60, 7), (76, 17), (80, 28), (75, 40), (60, 53), (40, 70), (20, 90), (82, 90)],
    "digit_3": [(20, 15), (40, 6), (62, 9), (78, 20), (77, 34), (60, 45), (40, 49), (60, 52), (78, 62), (82, 77), (70, 90), (46, 95), (22, 88)],
    "digit_4": [(25, 8), (20, 56), (78, 56), (76, 8), (76, 95)],
    "digit_5": [(80, 9), (24, 9), (22, 48), (45, 43), (66, 48), (80, 61), (80, 77), (65, 91), (43, 95), (20, 86)],
    "digit_6": [(77, 12), (55, 8), (33, 23), (22, 48), (20, 72), (35, 91), (59, 94), (78, 80), (80, 61), (66, 49), (46, 47), (24, 60)],
    "digit_7": [(18, 10), (84, 10), (38, 94)],
    "digit_8": [(50, 48), (28, 35), (24, 20), (36, 7), (58, 7), (76, 18), (72, 35), (50, 49), (27, 65), (23, 82), (38, 95), (61, 95), (78, 82), (73, 65), (50, 48)],
    "digit_9": [(77, 45), (60, 53), (35, 48), (22, 33), (27, 15), (46, 6), (67, 12), (79, 30), (77, 56), (67, 80), (48, 94)],
    "submit": [(79, 16), (64, 7), (41, 7), (23, 19), (23, 35), (41, 48), (61, 53), (78, 65), (79, 79), (62, 93), (40, 94), (20, 84)],
}


def resample(points, count=48):
    segments = [math.dist(a, b) for a, b in zip(points, points[1:])]
    total = sum(segments)
    result = []
    for i in range(count):
        distance = total * i / (count - 1)
        for j, length in enumerate(segments):
            if distance <= length or j == len(segments) - 1:
                fraction = min(1, distance / length)
                a, b = points[j], points[j + 1]
                result.append(tuple(a[k] + fraction * (b[k] - a[k]) for k in (0, 1)))
                break
            distance -= length
    return result


def generate():
    data = io.BytesIO()
    data.write(struct.pack(">hi", 1, len(SHAPES)))
    identifier = 1
    for name, points in SHAPES.items():
        encoded = name.encode("ascii")  # ASCII names have identical UTF-8 and Java modified UTF-8 bytes.
        data.write(struct.pack(">H", len(encoded)) + encoded + struct.pack(">i", 3))
        for angle, scale_x, scale_y in [(0, 1, 1), (-6, .88, 1.08), (6, 1.12, .91)]:
            radians = math.radians(angle)
            transformed = []
            for x, y in resample(points):
                x, y = (x - 50) * scale_x, (y - 50) * scale_y
                transformed.append((100 + x * math.cos(radians) - y * math.sin(radians), 100 + x * math.sin(radians) + y * math.cos(radians)))
            data.write(struct.pack(">qii", identifier, 1, len(transformed)))
            for i, (x, y) in enumerate(transformed):
                data.write(struct.pack(">ffq", x, y, i * 16))
            identifier += 1
    return data.getvalue(), (json.dumps(SHAPES, ensure_ascii=False, separators=(",", ":")) + "\n").encode()


def check_format(binary):
    stream = io.BytesIO(binary)
    def read(fmt):
        return struct.unpack(fmt, stream.read(struct.calcsize(fmt)))
    assert read(">hi") == (1, 11)
    identifiers = set()
    for expected in SHAPES:
        size, = read(">H")
        assert stream.read(size).decode("ascii") == expected
        assert read(">i") == (3,)
        for _ in range(3):
            identifier, strokes, points = read(">qii")
            assert identifier not in identifiers and strokes == 1 and points == 48
            identifiers.add(identifier)
            for i in range(points):
                x, y, time = read(">ffq")
                assert math.isfinite(x) and math.isfinite(y) and time == i * 16
    assert len(identifiers) == 33 and not stream.read()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Verify checked-in files without changing them")
    args = parser.parse_args()
    binary, guide = generate()
    check_format(binary)
    for target, content in [(RESOURCE, binary), (GUIDE, guide)]:
        if args.check:
            if not target.exists() or target.read_bytes() != content:
                raise SystemExit(f"Outdated resource: {target.relative_to(ROOT)}")
        else:
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(content)
    print(f"GestureStore v1: 11 names, 33 single-stroke samples, {len(binary)} bytes")


if __name__ == "__main__":
    main()
