"""Build the original mentor bust as a glTF 2.0 binary (Python standard library)."""
import json
import math
import struct
from pathlib import Path

PI = math.pi
TARGETS = ("jawOpen", "mouthRound", "mouthWide", "eyeBlink", "browRaise", "smile")
MATERIALS = {
    "skin": (0.83, 0.59, 0.51), "armor": (0.89, 0.93, 0.96),
    "joint": (0.10, 0.16, 0.21), "chrome": (0.39, 0.53, 0.62),
    "silver": (0.72, 0.80, 0.84), "strand": (0.95, 0.97, 0.99),
    "light": (0.0, 0.85, 1.0), "signal": (1.0, 0.275, 0.333),
    "ivory": (0.91, 0.94, 0.94), "iris": (0.33, 0.56, 0.65),
    "ink": (0.062, 0.082, 0.10), "brow": (0.23, 0.20, 0.22),
    "lip": (0.65, 0.34, 0.33), "lowerLip": (0.80, 0.45, 0.42),
    "cavity": (0.18, 0.045, 0.064),
}
ZERO = (0., 0., 0.)
groups = {}


def grid(name, joint, rows, cols, sample, morph=None):
    rows, cols = max(2, round(rows * .77)), max(2, round(cols * .78))
    points, indices = groups.setdefault((name, joint), ([], []))
    base = len(points)
    for r in range(rows + 1):
        for c in range(cols + 1):
            p = sample(c / cols, r / rows)
            points.append((p, morph(p) if morph else {}))
    for r in range(rows):
        for c in range(cols):
            a = base + r * (cols + 1) + c
            b = a + cols + 1
            indices.extend((a, b, a + 1, a + 1, b, b + 1))


def ellipsoid(name, joint, center, radii, rows=8, cols=16, tilt=0):
    def sample(u, v):
        t = (v - .5) * PI
        a = u * PI * 2
        x = radii[0] * math.cos(t) * math.sin(a)
        y = radii[1] * math.sin(t)
        return (center[0] + x * math.cos(tilt) - y * math.sin(tilt),
                center[1] + x * math.sin(tilt) + y * math.cos(tilt),
                center[2] + radii[2] * math.cos(t) * math.cos(a))
    grid(name, joint, rows, cols, sample)


def face_width(v):
    return .68 * (1 - max(0, v) ** 1.2 * .33)


def nose(x, y):
    return (.18 * math.exp(-(x / .113) ** 2 - ((y + .026) / .19) ** 2)
            + .10 * math.exp(-(x / .136) ** 2 - ((y - .108) / .068) ** 2))


def shape(x, y):
    return (nose(x, y)
            - .060 * math.exp(-((abs(x) - .28) / .19) ** 2 - ((y + .169) / .086) ** 2)
            + .042 * math.exp(-((abs(x) - .32) / .2) ** 2 - ((y - .058) / .15) ** 2))


def front(x, y):
    v = (y + .26) / .88
    return .61 * math.sqrt(max(0, 1 - v * v - (x / face_width(v)) ** 2)) + shape(x, y)


def face(u, v):
    t = (v - .5) * PI
    a = u * 2 * PI
    x = face_width(math.sin(t)) * math.cos(t) * math.sin(a)
    y = -.26 + .88 * math.sin(t)
    z = .61 * math.cos(t) * math.cos(a)
    return x, y, z + shape(x, y) * min(1, max(0, z) * 5)


def jaw(p):
    x, y, z = p
    f = max(0, min(1, (y - .30) / .27))
    return {"jawOpen": (0, f * .10, -f * .035)}


def hair(u, v):
    a = u * 2 * PI
    # The fringe splits off-centre. The back of the bob reaches the collar.
    edge = .63 + .88 * (1 - max(0, math.cos(a))) + .32 * math.exp(-((math.sin(a) + .55) / .23) ** 2)
    t = v * edge
    wave = 1 + .016 * math.sin(a * 29 + v * 4)
    return (.75 * math.sin(t) * math.sin(a) * wave - .043 * (1 - v),
            -.26 - .98 * math.cos(t), .68 * math.sin(t) * math.cos(a) * wave)


def eye(side, color, x, y, rx, ry, depth):
    def sample(u, v):
        dx = (u * 2 - 1) * rx
        dy = (v * 2 - 1) * ry * math.sqrt(max(0, 1 - (dx / rx) ** 2))
        px, py = x + side * .275 + dx, y + dy - side * dx * .14
        return px, py, front(px, py) + depth
    grid(color, 1, 4, 14, sample, lambda p: {"eyeBlink": (0, (y - (p[0] - x - side * .275) * side * .14 - p[1]) * .98, 0)})


def brow(side):
    def sample(u, v):
        a = (u * 2 - 1)
        x = side * .274 + a * .169
        y = -.322 + a * .022 * -side + a * a * .045 + v * .033 * (1 - a * a)
        return x, y, front(x, y) + .022
    grid("brow", 1, 2, 13, sample, lambda p: {"browRaise": (0, -.071 * (1 - abs(p[0] - side * .28)), -.005)})


def mouth(color, upper, lower):
    def sample(u, v):
        x = (u * 2 - 1) * .212
        arch = math.sqrt(max(0, 1 - (x / .212) ** 2))
        cupid = .014 * math.exp(-((abs(x) - .063) / .039) ** 2)
        line = .314 - .033 * (abs(x) / .212) ** 2
        y = line + (upper + (lower - upper) * v) * arch - (cupid if color == "lip" else 0) * (1 - v)
        return x, y, front(x, y) + (.022 if color == "cavity" else .036 + arch * .017)
    def morph(p):
        x, y, z = p
        edge = 1 - min(1, abs(x) / .212) ** 2
        lower_side = .47 if color == "lowerLip" else -.10 if color == "lip" else (y - (.314 - .033 * (abs(x) / .212) ** 2)) * 7.5 + .18
        return {"jawOpen": (0, edge * lower_side * .20, -.011),
                "mouthRound": (-x * .34, (y - .314) * .58, edge * .026),
                "mouthWide": (x * .24, 0, -.013),
                "smile": (x * .10, -.060 * (abs(x) / .212) ** 2, 0)}
    grid(color, 1, 3, 20, sample, morph)


def build():
    ellipsoid("joint", 0, (0, .92, -.07), (.39, .57, .32))
    for i in range(6):
        ellipsoid("chrome" if i % 2 == 0 else "joint", 0,
                  (0, .64 + i * .067, -.035), (.36 + i * .01, .05, .35), 5, 14)
    ellipsoid("joint", 0, (0, 1.41, -.10), (1.22, .54, .52), 12, 24)
    for side in (-1, 1):
        ellipsoid("armor", 0, (side * .81, 1.39, .04), (.57, .39, .51), 12, 24, side * .40)
        ellipsoid("chrome", 0, (side * .53, 1.20, .28), (.37, .15, .22), 8, 16, side * .37)
        ellipsoid("light", 0, (side * .85, 1.49, .50), (.21, .026, .031), 5, 12, side * .42)
        ellipsoid("signal", 0, (side * .50, 1.26, .522), (.039, .038, .022), 6, 12)
    ellipsoid("armor", 0, (0, 1.58, .29), (.53, .45, .31))
    ellipsoid("signal", 0, (0, 1.39, .59), (.065, .067, .025))
    grid("skin", 1, 34, 46, face, jaw)
    for side in (-1, 1):
        ellipsoid("joint", 1, (side * .635, -.084, -.07), (.19, .32, .20))
        ellipsoid("chrome", 1, (side * .738, -.085, -.002), (.129, .25, .155))
        ellipsoid("light", 1, (side * .806, -.124, .119), (.039, .12, .028), 6, 12)
        eye(side, "ink", 0, -.176, .171, .078, .032)
        eye(side, "ivory", 0, -.172, .155, .062, .039)
        eye(side, "iris", -.015, -.173, .064, .063, .053)
        eye(side, "ink", -.016, -.171, .030, .036, .060)
        eye(side, "strand", -.037, -.195, .013, .013, .068)
        brow(side)
        ellipsoid("signal", 1, (side * .511, -.284, front(side * .511, -.284) + .029), (.027, .033, .025), 6, 10)
        ellipsoid("chrome", 1, (side * .575, .205, front(side * .575, .205) + .034), (.062, .23, .077), 7, 14, side * -.38)
    mouth("cavity", -.008, .016)
    mouth("lip", -.052, -.006)
    mouth("lowerLip", .010, .065)
    grid("silver", 1, 24, 44, hair)
    def fringe(u, v, lift=0):
        x = -.49 + 1.13 * u
        crown = -.99 + .77 * u * u
        y = crown + v * .23 * math.sin(PI * u) ** .65
        z = front(x, y) + .050 + .029 * math.sin(PI * v) + lift
        return x, y, z

    grid("silver", 1, 9, 30, fringe)
    for index in range(7):
        def highlight(u, v, number=index):
            return fringe(u, .08 + number * .12 + v * .026, .008)
        grid("strand", 1, 2, 23, highlight)
    for side in (-1, 1):
        ellipsoid("silver", 1, (side * .64, .24, -.035), (.155, .62, .26), 14, 16, side * .09)
        ellipsoid("strand", 1, (side * .675, .22, .158), (.049, .52, .062), 10, 10, side * .12)
    for i in range(8):
        def strand(u, v, index=i):
            p = hair(.026 + index * .026 + (u - .5) * .009 + .14 * v ** 1.4, v * .96)
            return p[0] * 1.009, p[1] - .008, p[2] * 1.013
        grid("strand", 1, 12, 2, strand)


def export(path):
    binary = bytearray()
    views, accessors, primitives = [], [], []
    def write(fmt, values, kind, count, component, target=None, bounds=None):
        binary.extend(b"\0" * (-len(binary) % 4))
        payload = struct.pack("<" + str(len(values)) + fmt, *values)
        view = dict(buffer=0, byteOffset=len(binary), byteLength=len(payload))
        if target:
            view["target"] = target
        views.append(view)
        binary.extend(payload)
        entry = dict(bufferView=len(views)-1, componentType=component, type=kind, count=count)
        if bounds:
            entry["min"], entry["max"] = bounds
        accessors.append(entry)
        return len(accessors)-1

    materials = []
    for name, color in MATERIALS.items():
        entry = dict(name=name, pbrMetallicRoughness=dict(baseColorFactor=[*color, 1], metallicFactor=.25, roughnessFactor=.72))
        if name in ("light", "signal"):
            entry["emissiveFactor"] = color
        materials.append(entry)

    def xyz(values):
        return [k for x, y, z in values for k in (x, -y, z)]

    for (name, joint), (points, indices) in groups.items():
        positions = xyz([p for p, _ in points])
        n = len(points)
        bounds = [[f(positions[i::3]) for i in range(3)] for f in (min, max)]
        attributes = {
            "POSITION": write("f", positions, "VEC3", n, 5126, 34962, bounds),
            "JOINTS_0": write("B", [joint, 0, 0, 0] * n, "VEC4", n, 5121, 34962),
            "WEIGHTS_0": write("f", [1., 0., 0., 0.] * n, "VEC4", n, 5126, 34962),
        }
        targets = []
        for key in TARGETS:
            delta = xyz([m.get(key, ZERO) for _, m in points])
            targets.append({"POSITION": write("f", delta, "VEC3", n, 5126, 34962,
                                              [[f(delta[i::3]) for i in range(3)] for f in (min, max)])})
        primitives.append(dict(attributes=attributes, indices=write("H", indices, "SCALAR", len(indices), 5123, 34963),
                               material=list(MATERIALS).index(name), targets=targets, mode=4))
    binary.extend(b"\0" * (-len(binary) % 4))
    gltf = dict(asset=dict(version="2.0", generator="Sócrates AI"),
                buffers=[dict(byteLength=len(binary))], bufferViews=views, accessors=accessors,
                materials=materials, meshes=[dict(primitives=primitives, weights=[0]*len(TARGETS), extras=dict(targetNames=TARGETS))],
                nodes=[dict(name="Mentora", mesh=0, skin=0), dict(name="Torso", children=[2]), dict(name="Cabeza")],
                skins=[dict(joints=[1, 2], skeleton=1)], scene=0, scenes=[dict(nodes=[0, 1])])
    meta = json.dumps(gltf, separators=(",", ":")).encode()
    meta += b" " * (-len(meta) % 4)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(meta) + len(binary))
                     + struct.pack("<I4s", len(meta), b"JSON") + meta
                     + struct.pack("<I4s", len(binary), b"BIN\0") + binary)
    print(f"{sum(len(p) for p, _ in groups.values())} vertices, {sum(len(i)//3 for _, i in groups.values())} triangles, {path.stat().st_size} bytes")


if __name__ == "__main__":
    build()
    export(Path(__file__).resolve().parents[1] / "assets/models/mentor.glb")
