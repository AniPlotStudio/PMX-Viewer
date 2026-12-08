#!/usr/bin/env python3
"""Generates the sample model samples/CrystalCluster.pmx: a cluster of crystals on a hexagonal pedestal.
The geometry is original to this repository and released under the same license; free to use for testing and screenshots."""
import math, struct, pathlib

materials = []   # (name, English name, rgba, triangle list)

def add(name, en, rgba, tris):
    materials.append((name, en, rgba, tris))

def crystal(cx, cz, radius, height, tip, tilt_x, tilt_z, sides=6):
    """Hexagonal prism + pointed tip, tilted about the bottom center"""
    def tilt(p):
        x, y, z = p
        y, z = y * math.cos(tilt_x) - z * math.sin(tilt_x), y * math.sin(tilt_x) + z * math.cos(tilt_x)
        x, y = x * math.cos(tilt_z) - y * math.sin(tilt_z), x * math.sin(tilt_z) + y * math.cos(tilt_z)
        return (x + cx, y, z + cz)
    ring = lambda y: [(radius * math.cos(2 * math.pi * i / sides), y, radius * math.sin(2 * math.pi * i / sides)) for i in range(sides)]
    bottom, top = ring(0), ring(height)
    apex = (0, height + tip, 0)
    tris = []
    for i in range(sides):
        j = (i + 1) % sides
        tris += [(bottom[i], top[i], top[j]), (bottom[i], top[j], bottom[j])]   # sides
        tris += [(top[i], apex, top[j])]                                       # tip
        tris += [(bottom[j], (0, 0, 0), bottom[i])]                            # bottom
    return [tuple(tilt(p) for p in t) for t in tris]

def pedestal(r, h, sides=6):
    tris = []
    for i in range(sides):
        a = 2 * math.pi * i / sides + math.pi / 6
        b = 2 * math.pi * (i + 1) / sides + math.pi / 6
        p0, p1 = (r * math.cos(a), 0, r * math.sin(a)), (r * math.cos(b), 0, r * math.sin(b))
        q0, q1 = (p0[0], h, p0[2]), (p1[0], h, p1[2])
        tris += [(p0, q0, q1), (p0, q1, p1), (q0, (0, h, 0), q1), (p1, (0, 0, 0), p0)]
    return tris

H = 1.2  # pedestal height
lift = lambda tris: [tuple((x, y + H, z) for x, y, z in t) for t in tris]
add("台座", "Pedestal", (0.32, 0.30, 0.40, 1), pedestal(6, H))
add("紫水晶", "Amethyst", (0.72, 0.52, 0.95, 1), lift(crystal(0, 0, 1.1, 7, 2.2, 0, 0) + crystal(-2.2, 1.0, 0.7, 4, 1.4, 0.25, 0.35)))
add("粉水晶", "Rose Quartz", (0.98, 0.62, 0.78, 1), lift(crystal(2.0, -0.6, 0.8, 5, 1.6, -0.2, -0.4) + crystal(0.6, 2.2, 0.55, 3, 1.1, 0.45, -0.1)))
add("黄水晶", "Citrine", (1.0, 0.86, 0.45, 1), lift(crystal(-1.4, -2.0, 0.65, 3.6, 1.2, -0.4, 0.3) + crystal(2.6, 1.9, 0.45, 2.4, 0.9, 0.3, -0.6)))

def normal(a, b, c):
    u = [b[i] - a[i] for i in range(3)]; v = [c[i] - a[i] for i in range(3)]
    n = (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
    l = math.sqrt(sum(x * x for x in n)) or 1
    return tuple(x / l for x in n)

out = bytearray()
def i32(v): out.extend(struct.pack("<i", v))
def f32(*v): out.extend(struct.pack("<%df" % len(v), *v))
def text(s): b = s.encode("utf-16-le"); i32(len(b)); out.extend(b)

out += b"PMX "; f32(2.0)
out += bytes([8, 0, 0, 4, 1, 1, 1, 1, 1])          # UTF-16, 4-byte vertex indices, 1 byte for the rest
text("水晶"); text("Crystal Cluster")
text("PMX Viewer 示例模型"); text("Sample model for PMX Viewer. Same license as the repository.")
verts, faces = [], []
for _, _, _, tris in materials:
    for a, b, c in tris:
        # This script draws counter-clockwise in a right-handed system, while PMX is left-handed: negate z and reverse the winding
        A, B, C = [(p[0], p[1], -p[2]) for p in (a, b, c)]
        n = normal(A, C, B)
        n = (n[0], n[1], n[2])
        base = len(verts)
        verts += [(A, n), (C, n), (B, n)]
        faces += [base, base + 1, base + 2]
i32(len(verts))
for p, n in verts:
    f32(*p); f32(*n); f32(0, 0)
    out.append(0); out.append(0)                     # BDEF1, bone 0
    f32(1)
i32(len(faces))
for i in faces: i32(i)
i32(0)                                               # no texture
i32(len(materials))
for name, en, (r, g, b, a), tris in materials:
    text(name); text(en)
    f32(r, g, b, a); f32(0.4, 0.4, 0.4, 20); f32(r * 0.4, g * 0.4, b * 0.4)
    out.append(1)                                    # double-sided
    f32(0, 0, 0, 1, 0)
    out += bytes([0xFF, 0xFF, 0, 1, 0])              # no texture, no sphere, shared toon 0
    text("")
    i32(len(tris) * 3)
i32(1); text("センター"); text("center"); f32(0, 0, 0); out.append(0xFF); i32(0); out += struct.pack("<H", 0x001E); f32(0, 1, 0)
for _ in range(4): i32(0)                            # no morphs, display frames, rigid bodies or joints
pathlib.Path(__file__).resolve().parent.parent.joinpath("samples/CrystalCluster.pmx").write_bytes(out)
print("vertices", len(verts), "triangles", len(faces) // 3, "materials", len(materials))
