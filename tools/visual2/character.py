"""PB-VISUAL-002 common SD baseball player, built in Blender (bpy) for prerendered frames.

One model for every player: a chibi body about three heads tall (2.0 model units; the render scales it to 1.55 m)
with a painted anime face, spiky hair clumps, a batting helmet with an ear flap or a cap, a grey-white jersey with
piping, chest mark and back number, a navy undershirt, belt, baggy pants with a side stripe, batting gloves, cleats,
a bat or a fielder's glove.

Customisation (build parameters, see LOOK): face preset, hair style and colour, skin tone, number, headwear,
equipment. Team colours are not baked: every team-coloured surface renders in a neutral grey and a mask render marks it
(R team colour, G skin, B hair), so the game tints frames per club (scripts/ui/characters/v2/v2_tint.gdshader).

Geometry is built in the solver's frame (tools/visual2/sdrig.py: +Y up, facing +Z, +X the player's left) and skinned
here with linear blend skinning: weights come from distances to the rest bone segments of the bones each part may
follow, rigid parts follow one bone. Posing writes vertex positions directly (no Blender armature).
"""
import math
import os

import bpy
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

import ballpark
import sdrig

HERE = os.path.dirname(os.path.abspath(__file__))
FONT = os.path.join(HERE, "..", "..", "assets", "fonts", "diamond_sans_korean.otf")
SCALE = 0.775  # model units -> metres (2.0 units tall -> 1.55 m)
G2B = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)  # solver frame -> Blender (Z up, facing -Y)

LOOK = {
    "face": "sharp",          # sharp | round
    "eyes": "#6b3d22",        # iris colour
    "hair": "#2a2128",
    "hair_style": "spiky",    # spiky | short
    "skin": "#fcc0a0",
    "number": "17",
    "headwear": "helmet",     # helmet | cap
    "flap": "left",           # ear flap side of the helmet (left for a right-handed batter)
    "bat": True,
    "glove": False,
    "elbow_guard": True,
    "uniform": "player",      # player | umpire (team-coloured shirt, plain grey trousers, no number)
    "catcher_gear": False,    # chest protector, shin guards and mask
}
KIT_GREY = "#8c8f96"          # team-coloured surfaces render in this grey; the game tints them
JERSEY = "#eceef1"
PANTS = "#dcdee4"
MASK = {"kit": (1, 0, 0), "skin": (0, 1, 0), "hair": (0, 0, 1), "none": (0, 0, 0)}

HEAD_C = np.array([0.0, 1.60, 0.005])
HEAD_R = np.array([0.268, 0.282, 0.262])


# --- Mesh building ------------------------------------------------------------------------------------------------

class Part:
    """Vertices (solver frame), faces, per-corner UVs, material slot, mask, and the bones it follows."""

    def __init__(self, name, verts, faces, uvs=None, material="jersey", bones=None, rigid=None, smooth=True,
                 subdivide=1, weight_bias=None):
        self.name = name
        self.verts = np.asarray(verts, float)
        self.faces = [list(f) for f in faces]
        self.uvs = uvs  # list per face of [(u, v), ...] or None
        self.material = material
        self.bones = bones or []
        self.rigid = rigid
        self.smooth = smooth
        self.subdivide = subdivide
        self.weight_bias = weight_bias or {}


def superellipse(n, power):
    t = np.linspace(0, 2 * math.pi, n, endpoint=False)
    c, s = np.cos(t), np.sin(t)
    e = 2.0 / power
    return np.sign(c) * np.abs(c) ** e, np.sign(s) * np.abs(s) ** e, t


def orient(verts, faces):
    """Flips the winding so normals point outward (positive signed volume)."""
    v = np.asarray(verts)
    vol = 0.0
    centre = v.mean(axis=0)
    for f in faces:
        a = v[f[0]] - centre
        for k in range(1, len(f) - 1):
            vol += np.dot(a, np.cross(v[f[k]] - centre, v[f[k + 1]] - centre))
    if vol < 0:
        return [list(reversed(f)) for f in faces], True
    return faces, False


def loft(centres, us, vs, rx, rz, n=24, power=2.0, caps=(True, True), u_offset=0.0):
    """Rings of superellipses: centre[i] + us[i] * rx[i] * cos + vs[i] * rz[i] * sin. Returns verts, faces, uvs."""
    cx, sx, _ = superellipse(n, power)
    k = len(centres)
    verts = []
    for i in range(k):
        for j in range(n):
            verts.append(centres[i] + us[i] * rx[i] * cx[j] + vs[i] * rz[i] * sx[j])
    faces, uvs = [], []
    for i in range(k - 1):
        for j in range(n):
            j2 = (j + 1) % n
            faces.append([i * n + j, i * n + j2, (i + 1) * n + j2, (i + 1) * n + j])
            u0, u1 = j / n + u_offset, (j + 1) / n + u_offset
            v0, v1 = i / (k - 1), (i + 1) / (k - 1)
            uvs.append([(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
    for end, cap in ((0, caps[0]), (k - 1, caps[1])):
        if not cap:
            continue
        centre_index = len(verts)
        # A slightly domed cap.
        normal = centres[min(end + 1, k - 1)] - centres[max(end - 1, 0)]
        normal = normal / np.linalg.norm(normal) * (-1 if end == 0 else 1)
        verts.append(centres[end] + normal * 0.35 * min(rx[end], rz[end]))
        vv = 0.0 if end == 0 else 1.0
        for j in range(n):
            j2 = (j + 1) % n
            faces.append([end * n + j, end * n + j2, centre_index])
            uvs.append([(j / n + u_offset, vv), ((j + 1) / n + u_offset, vv), ((j + 0.5) / n + u_offset, vv)])
    verts = np.array(verts)
    faces2, flipped = orient(verts, faces)
    if flipped:
        uvs = [list(reversed(uv)) for uv in uvs]
    return verts, faces2, uvs


def path_frames(points, up=(0, 0, 1.0)):
    """Parallel-transport frames along a polyline: tangents, u, v (u starts toward `up` projected)."""
    points = np.asarray(points, float)
    tangents = np.gradient(points, axis=0)
    tangents /= np.linalg.norm(tangents, axis=1)[:, None]
    u = np.asarray(up, float) - tangents[0] * np.dot(up, tangents[0])
    if np.linalg.norm(u) < 1e-6:
        u = np.cross(tangents[0], (1, 0, 0))
    u /= np.linalg.norm(u)
    us, vs = [], []
    for t in tangents:
        u = u - t * np.dot(u, t)
        u /= np.linalg.norm(u)
        us.append(u.copy())
        vs.append(np.cross(t, u))
    return tangents, np.array(us), np.array(vs)


def tube(points, radii, n=20, up=(0, 0, 1.0), flatten=1.0, caps=(True, True), power=2.0, u_offset=0.0):
    points = np.asarray(points, float)
    _, us, vs = path_frames(points, up)
    radii = np.asarray(radii, float)
    return loft(points, us, vs, radii, radii * flatten, n=n, power=power, caps=caps, u_offset=u_offset)


def bezier(p0, p1, p2, count):
    t = np.linspace(0, 1, count)[:, None]
    return (1 - t) ** 2 * p0 + 2 * (1 - t) * t * p1 + t * t * p2


def ellipsoid(centre, radii, n=24, m=14, power=2.0, basis=None):
    """UV ellipsoid with poles along local y."""
    centre = np.asarray(centre, float)
    basis = np.eye(3) if basis is None else basis
    verts, faces, uvs = [], [], []
    e = 2.0 / power
    for i in range(1, m):
        th = math.pi * i / m
        y = math.cos(th)
        r = math.sin(th)
        y = math.copysign(abs(y) ** e, y)
        r = abs(r) ** e
        for j in range(n):
            ph = 2 * math.pi * j / n
            c, s = math.cos(ph), math.sin(ph)
            local = np.array([math.copysign(abs(c) ** e, c) * r * radii[0], y * radii[1],
                              math.copysign(abs(s) ** e, s) * r * radii[2]])
            verts.append(centre + basis @ local)
    top = len(verts)
    verts.append(centre + basis @ np.array([0, radii[1], 0]))
    bottom = len(verts)
    verts.append(centre + basis @ np.array([0, -radii[1], 0]))
    for i in range(m - 2):
        for j in range(n):
            j2 = (j + 1) % n
            faces.append([i * n + j, i * n + j2, (i + 1) * n + j2, (i + 1) * n + j])
            uvs.append([(j / n, 1 - i / m), ((j + 1) / n, 1 - i / m), ((j + 1) / n, 1 - (i + 1) / m), (j / n, 1 - (i + 1) / m)])
    for j in range(n):
        j2 = (j + 1) % n
        faces.append([j2, j, top])
        uvs.append([((j + 1) / n, 1), (j / n, 1), ((j + .5) / n, 1)])
        last = (m - 2) * n
        faces.append([last + j, last + j2, bottom])
        uvs.append([(j / n, 0), ((j + 1) / n, 0), ((j + .5) / n, 0)])
    verts = np.array(verts)
    faces2, flipped = orient(verts, faces)
    if flipped:
        uvs = [list(reversed(uv)) for uv in uvs]
    return verts, faces2, uvs


def look_basis(forward, up=(0, 1.0, 0)):
    """Columns x, y(up-ish), z(forward)."""
    z = np.asarray(forward, float)
    z /= np.linalg.norm(z)
    x = np.cross(np.asarray(up, float), z)
    if np.linalg.norm(x) < 1e-6:
        x = np.array([1.0, 0, 0])
    x /= np.linalg.norm(x)
    y = np.cross(z, x)
    return np.column_stack([x, y, z])


def bone_basis(bone):
    """Local frame of a rest bone: y along the bone, z toward the player's front-ish."""
    head, tail = sdrig.REST[bone], sdrig.tail(bone)
    y = (tail - head) / np.linalg.norm(tail - head)
    z = np.array([0, 0, 1.0]) - y * y[2]
    z /= np.linalg.norm(z)
    return np.column_stack([np.cross(y, z), y, z])


# --- Body parts ---------------------------------------------------------------------------------------------------

def torso():
    # y, half-width, half-depth, z offset
    rings = [(0.80, 0.160, 0.118, 0.0), (0.88, 0.168, 0.124, 0.0), (0.93, 0.182, 0.132, 0.004),
             (1.02, 0.196, 0.138, 0.010), (1.11, 0.205, 0.134, 0.006), (1.18, 0.200, 0.124, 0.0),
             (1.235, 0.168, 0.108, -0.004), (1.275, 0.112, 0.088, -0.006), (1.30, 0.072, 0.070, -0.006)]
    centres = [np.array([0, y, z]) for y, _, _, z in rings]
    us = [np.array([1.0, 0, 0])] * len(rings)
    vs = [np.array([0, 0, 1.0])] * len(rings)
    # Sturdier build: a broader chest and a deeper body (half-width up to +8 %, depth +10 %).
    wide = [1.0 + 0.08 * min(1.0, max(0.0, (y - 0.80) / 0.31)) for y, _, _, _ in rings]
    verts, faces, uvs = loft(centres, us, vs, [r[1] * f for r, f in zip(rings, wide)], [r[2] * 1.1 for r in rings],
                             n=40, power=2.4)
    return Part("Jersey", verts, faces, uvs, "jersey", ["hips", "spine", "chest", "upper_arm.L", "upper_arm.R"],
                weight_bias={"upper_arm.L": 0.25, "upper_arm.R": 0.25})


def sleeves(part_list):
    for side, sign in (("L", 1.0), ("R", -1.0)):
        shoulder = sdrig.REST["upper_arm." + side]
        elbow = sdrig.REST["forearm." + side]
        d = (elbow - shoulder) / np.linalg.norm(elbow - shoulder)
        start = shoulder - d * 0.03 + np.array([-0.045 * sign, -0.012, 0])
        end = shoulder + d * 0.115
        pts = [start + (end - start) * t for t in np.linspace(0, 1, 6)]
        radii = [r * 1.12 for r in (0.064, 0.075, 0.080, 0.081, 0.080, 0.079)]
        verts, faces, uvs = tube(pts, radii, n=28, up=(0, 0, 1.0), caps=(True, False))
        part_list.append(Part("Sleeve" + side, verts, faces, uvs, "sleeve", ["chest", "upper_arm." + side],
                              weight_bias={"chest": 0.6}))


def arms(part_list, look):
    for side in ("L", "R"):
        s, e, w = sdrig.REST["upper_arm." + side], sdrig.REST["forearm." + side], sdrig.REST["hand." + side]
        pts = list(bezier(s, e, e, 6)) + list(bezier(e, e, w, 7))[1:]
        radii = list(np.linspace(0.069, 0.060, 6)) + list(np.linspace(0.060, 0.046, 7))[1:]
        verts, faces, uvs = tube(pts, radii, n=18, caps=(True, True))
        part_list.append(Part("Arm" + side, verts, faces, uvs, "undershirt",
                              ["upper_arm." + side, "forearm." + side, "hand." + side], weight_bias={"hand." + side: 0.4}))
        guard_side = "L" if look.get("flap", "left") == "left" else "R"
        if look.get("elbow_guard") and side == guard_side:
            d = (w - e) / np.linalg.norm(w - e)
            basis = look_basis(np.array([0, 0, -1.0]), d)
            v, f, uv = ellipsoid(e + d * 0.035 + np.array([0, 0, -0.01]), (0.068, 0.09, 0.066), n=20, m=12, power=2.4,
                                 basis=np.column_stack([basis[:, 0], d, np.cross(basis[:, 0], d)]))
            part_list.append(Part("ElbowGuard", v, f, uv, "kit_gloss", ["upper_arm." + side, "forearm." + side],
                                  weight_bias={"upper_arm." + side: 0.5}))


def hands(part_list, look):
    for side, sign in (("L", 1.0), ("R", -1.0)):
        bone = "hand." + side
        basis = bone_basis(bone)
        fist = sdrig.REST["fist." + side]
        glove = look.get("glove") and side == "L"
        if glove:
            # Fielder's mitt: a big flattened pad, the pocket toward the player's front, fingers past the fist.
            centre = fist + basis @ np.array([0.0, 0.05, 0.0])
            v, f, uv = ellipsoid(centre, (0.105, 0.135, 0.052), n=26, m=16, power=2.3,
                                 basis=basis @ np.array([[1, 0, 0], [0, 1, 0], [0, 0, 1.0]]))
            part_list.append(Part("Mitt" + side, v, f, uv, "leather", rigid=bone))
            v, f, uv = ellipsoid(centre + basis @ np.array([0.03 * sign, -0.02, 0.05]), (0.07, 0.09, 0.03), n=18, m=10,
                                 power=2.2, basis=basis)
            part_list.append(Part("MittPocket" + side, v, f, uv, "leather_dark", rigid=bone))
            continue
        v, f, uv = ellipsoid(fist, (0.050, 0.055, 0.052), n=22, m=12, power=2.6, basis=basis)
        part_list.append(Part("Fist" + side, v, f, uv, "glove", rigid=bone))
        # Wrist strap in the team colour.
        cuff = sdrig.REST[bone] + basis @ np.array([0, 0.012, 0])
        v, f, uv = ellipsoid(cuff, (0.047, 0.022, 0.047), n=22, m=8, power=2.2, basis=basis)
        part_list.append(Part("Strap" + side, v, f, uv, "kit", rigid=bone))
        # Thumb over the fingers.
        thumb_base = fist + basis @ np.array([-0.02 * sign, 0.0, 0.045])
        thumb_tip = fist + basis @ np.array([0.012 * sign, 0.028, 0.05])
        v, f, uv = tube(bezier(thumb_base, (thumb_base + thumb_tip) / 2 + basis @ np.array([0, 0, 0.012]), thumb_tip, 5),
                        [0.019, 0.019, 0.018, 0.016, 0.013], n=12)
        part_list.append(Part("Thumb" + side, v, f, uv, "glove", rigid=bone))


def pants(part_list):
    rings = [(0.885, 0.170, 0.128, 0.0), (0.84, 0.178, 0.133, 0.0), (0.77, 0.186, 0.138, 0.0),
             (0.715, 0.172, 0.124, -0.004), (0.685, 0.140, 0.095, -0.01), (0.67, 0.090, 0.060, -0.012)]
    centres = [np.array([0, y, z]) for y, _, _, z in rings]
    verts, faces, uvs = loft(centres, [np.array([1.0, 0, 0])] * len(rings), [np.array([0, 0, 1.0])] * len(rings),
                             [r[1] for r in rings], [r[2] for r in rings], n=36, power=2.3, caps=(False, True))
    part_list.append(Part("PantsSeat", verts, faces, uvs, "pants_plain", ["hips", "thigh.L", "thigh.R"],
                          weight_bias={"thigh.L": 0.35, "thigh.R": 0.35}))
    for side, sign in (("L", 1.0), ("R", -1.0)):
        hip, knee, ankle = sdrig.REST["thigh." + side], sdrig.REST["shin." + side], sdrig.REST["foot." + side]
        top = hip + np.array([-0.012 * sign, 0.09, 0])
        pts = list(bezier(top, hip, knee, 7)) + list(bezier(knee, (knee + ankle) / 2, ankle + np.array([0, 0.045, 0]), 7))[1:]
        radii = [r * 1.08 for r in (0.118, 0.116, 0.112, 0.106, 0.100, 0.094, 0.090, 0.092, 0.093, 0.092, 0.089, 0.086,
                                    0.088)]
        # u = 0 on the outside of the leg (the side stripe).
        verts, faces, uvs = tube(pts, radii, n=26, up=(sign, 0, 0), caps=(False, False), u_offset=0.0)
        part_list.append(Part("Leg" + side, verts, faces, uvs, "pants",
                              ["hips", "thigh." + side, "shin." + side], weight_bias={"hips": 0.5}))


def belt(part_list):
    y0, y1 = 0.842, 0.885
    centres = [np.array([0, y, 0]) for y in (y0, (y0 + y1) / 2, y1)]
    verts, faces, uvs = loft(centres, [np.array([1.0, 0, 0])] * 3, [np.array([0, 0, 1.0])] * 3,
                             [0.181, 0.184, 0.180], [0.137, 0.139, 0.135], n=36, power=2.3, caps=(False, False))
    part_list.append(Part("Belt", verts, faces, uvs, "belt", rigid="hips"))
    v, f, uv = ellipsoid((0, 0.864, 0.139), (0.030, 0.022, 0.008), n=12, m=6, power=3.0)
    part_list.append(Part("Buckle", v, f, uv, "metal", rigid="hips"))


def shoes(part_list):
    for side in ("L", "R"):
        ankle = sdrig.REST["foot." + side]
        basis = np.eye(3)
        upper = ankle + np.array([0, -0.025, 0.045])
        v, f, uv = ellipsoid(upper, (0.068, 0.058, 0.132), n=24, m=12, power=2.5, basis=basis)
        part_list.append(Part("Shoe" + side, v, f, uv, "kit_shoe", rigid="foot." + side))
        sole = ankle + np.array([0, -0.072, 0.045])
        v, f, uv = ellipsoid(sole, (0.071, 0.018, 0.138), n=24, m=8, power=3.0, basis=basis)
        part_list.append(Part("Sole" + side, v, f, uv, "sole", rigid="foot." + side))
        # The pants hem sock band (team colour) just above the shoe.
        v, f, uv = ellipsoid(ankle + np.array([0, 0.035, -0.01]), (0.066, 0.035, 0.066), n=20, m=8, power=2.2)
        part_list.append(Part("Sock" + side, v, f, uv, "kit", rigid="foot." + side))


def neck(part_list):
    pts = [np.array([0, y, 0.0]) for y in np.linspace(1.22, 1.45, 5)]
    verts, faces, uvs = tube(pts, [0.078, 0.074, 0.072, 0.074, 0.08], n=18, up=(0, 0, 1.0))
    part_list.append(Part("Neck", verts, faces, uvs, "skin", ["chest", "neck", "head"]))


def head(part_list, look):
    n, m = 64, 40
    verts, faces, uvs = [], [], []
    for i in range(1, m):
        th = math.pi * i / m
        for j in range(n):
            ph = 2 * math.pi * j / n
            d = np.array([math.sin(th) * math.sin(ph), math.cos(th), math.sin(th) * math.cos(ph)])
            p = d * HEAD_R
            # Chibi jaw: narrower and forward under the cheeks, a soft small chin.
            below = max(0.0, -d[1])
            p[0] *= 1.0 - 0.30 * below ** 1.6
            p[2] *= 1.0 - 0.12 * below ** 1.4
            p[2] += 0.035 * below ** 2 * max(d[2], 0)
            p[1] *= 1.0 - 0.05 * below
            # Cheeks puff slightly; flat-ish face plane.
            front = max(d[2], 0.0)
            p[2] -= 0.022 * front ** 3 * (1 - abs(d[1]))
            p[0] *= 1.0 + 0.035 * front * max(0.0, 0.35 - abs(d[1] + 0.2))
            verts.append(HEAD_C + p)
    top = len(verts)
    verts.append(HEAD_C + np.array([0, HEAD_R[1], 0]))
    bottom = len(verts)
    verts.append(HEAD_C + np.array([0, -HEAD_R[1] * 0.95, 0.02]))
    for i in range(m - 2):
        for j in range(n):
            j2 = (j + 1) % n
            faces.append([i * n + j, i * n + j2, (i + 1) * n + j2, (i + 1) * n + j])
    for j in range(n):
        j2 = (j + 1) % n
        faces.append([j2, j, top])
        last = (m - 2) * n
        faces.append([last + j, last + j2, bottom])
    verts = np.array(verts)
    faces, _ = orient(verts, faces)
    # Face texture: a front projection (the paint fades out toward the sides in the texture itself).
    for f in faces:
        uvs.append([(0.5 + (verts[k][0] - HEAD_C[0]) / 0.62, 0.5 + (verts[k][1] - HEAD_C[1]) / 0.62) for k in f])
    part_list.append(Part("Head", verts, faces, uvs, "face", rigid="head", subdivide=1))
    flap = {"left": "L", "right": "R"}.get(look.get("flap", "left")) if look.get("headwear") != "cap" else None
    for side, sign in (("L", 1.0), ("R", -1.0)):
        if side == flap:
            continue  # under the helmet's ear flap
        c = HEAD_C + np.array([0.25 * sign, -0.045, -0.015])
        v, f, uv = ellipsoid(c, (0.03, 0.062, 0.045), n=16, m=10, basis=look_basis((sign, 0, 0.25)))
        part_list.append(Part("Ear" + side, v, f, uv, "skin", rigid="head"))


def hair(part_list, look, rng):
    """Flat pointed locks lying on the head: bangs under the brim, sideburns, the nape below the helmet or cap.

    Each lock starts under the headwear and runs down the head's surface (a meridian), lifting off a little toward
    its tip; it is wide along the head and thin across it.
    """
    style = look.get("hair_style", "spiky")
    if style == "none":
        return
    length = 1.0 if style == "spiky" else 0.65
    cap = look.get("headwear") == "cap"
    locks = []  # azimuth (deg from the front, + toward the left), start polar, run (deg), width, lift, sweep (deg)
    for k, az in enumerate(np.linspace(-48, 48, 7)):
        locks.append((az + rng.uniform(-3, 3), 70 if cap else 73, 24 + rng.uniform(-3, 5), 0.075, 0.008, -az * 0.25))
    for sign in (1, -1):
        locks.append((sign * 74 + rng.uniform(-3, 3), 80, 30, 0.07, 0.01, -sign * 6))
        locks.append((sign * 90 + rng.uniform(-3, 3), 84, 28, 0.068, 0.01, sign * 4))
        locks.append((sign * 108 + rng.uniform(-3, 3), 84, 30, 0.07, 0.02, sign * 8))
    for az in np.linspace(128, 232, 9):
        locks.append((az + rng.uniform(-4, 4), 92 if cap else 96, 26 + rng.uniform(-3, 5), 0.08, 0.035,
                      (180 - az) * 0.15))
    for idx, (az, pol, run, width, lift, sweep) in enumerate(locks):
        pts, normals = [], []
        steps = 8
        for i in range(steps):
            s = i / (steps - 1)
            a = math.radians(az + sweep * s)
            p = math.radians(pol + run * length * s)
            d = np.array([math.sin(p) * math.sin(a), math.cos(p), math.sin(p) * math.cos(a)])
            pts.append(HEAD_C + d * HEAD_R * (1.0 + 0.012 + lift * s * s / 0.28))
            normals.append(d)
        pts = np.array(pts)
        tangent = np.gradient(pts, axis=0)
        tangent /= np.linalg.norm(tangent, axis=1)[:, None]
        across = np.cross(np.array(normals), tangent)
        across /= np.linalg.norm(across, axis=1)[:, None]
        normal = np.cross(tangent, across)
        profile = np.array([0.55, 0.95, 1.0, 0.92, 0.75, 0.52, 0.28, 0.04])
        verts, faces, uvs = loft(pts, list(across), list(normal), width * 0.5 * profile,
                                 np.maximum(0.016 * profile, 0.003), n=10, power=1.6, caps=(True, False))
        part_list.append(Part("Hair%02d" % idx, verts, faces, uvs, "hair", rigid="head", subdivide=1))


def shell(name, centre, radius, rim, material, part_list, thickness=0.02, n=72, m=26):
    """Head shell (helmet or cap crown) from the top down to rim(azimuth) polar degrees."""
    verts, faces, uvs = [], [], []
    for layer, r in enumerate((radius, radius - thickness)):
        for i in range(1, m + 1):
            for j in range(n):
                az = 2 * math.pi * j / n
                th = math.radians(rim(math.degrees(az))) * i / m
                d = np.array([math.sin(th) * math.sin(az), math.cos(th), math.sin(th) * math.cos(az)])
                verts.append(centre + d * r)
        verts.append(centre + np.array([0, r[1], 0]))
    per = m * n + 1
    for layer in range(2):
        o = layer * per
        for i in range(m - 1):
            for j in range(n):
                j2 = (j + 1) % n
                f = [o + i * n + j, o + i * n + j2, o + (i + 1) * n + j2, o + (i + 1) * n + j]
                faces.append(f if layer == 0 else list(reversed(f)))
        for j in range(n):
            j2 = (j + 1) % n
            f = [o + j2, o + j, o + m * n]
            faces.append(f if layer == 0 else list(reversed(f)))
    # The rim band.
    for j in range(n):
        j2 = (j + 1) % n
        a, b = (m - 1) * n + j, (m - 1) * n + j2
        faces.append([b, a, per + a, per + b])
    verts = np.array(verts)
    faces, _ = orient(verts, faces)
    for f in faces:
        # u = 0.5 at the front (the seam at the back).
        uvs.append([(math.atan2(verts[k][0] - centre[0], verts[k][2] - centre[2]) / (2 * math.pi) + 0.5,
                     (verts[k][1] - centre[1]) / radius[1] * 0.5 + 0.5) for k in f])
    part_list.append(Part(name, verts, faces, uvs, material, rigid="head", subdivide=1))


def brim(name, centre, radius, span, rim_polar, reach, droop, material, part_list, thickness=0.014):
    rows = []
    for t in np.linspace(0, 1, 6):
        row = []
        for az in np.linspace(-span, span, 25):
            a = math.radians(az)
            th = math.radians(rim_polar(az))
            d = np.array([math.sin(th) * math.sin(a), math.cos(th), math.sin(th) * math.cos(a)])
            base = centre + d * radius
            profile = math.cos(math.radians(az) / math.radians(span) * math.pi / 2) ** 0.6
            out = np.array([math.sin(a), 0, math.cos(a)])
            p = base + out * (reach * profile * t) + np.array([0, -droop * (t ** 1.5) * profile - 0.004, 0])
            row.append(p)
        rows.append(row)
    rows = np.array(rows)
    verts, faces, uvs = [], [], []
    k, n = rows.shape[:2]
    for layer, off in enumerate((0.0, -thickness)):
        for i in range(k):
            for j in range(n):
                verts.append(rows[i, j] + np.array([0, off, 0]))
    for layer in range(2):
        o = layer * k * n
        for i in range(k - 1):
            for j in range(n - 1):
                f = [o + i * n + j, o + i * n + j + 1, o + (i + 1) * n + j + 1, o + (i + 1) * n + j]
                faces.append(f if layer == 1 else list(reversed(f)))
    o = k * n
    for i in range(k - 1):
        faces.append([i * n, (i + 1) * n, o + (i + 1) * n, o + i * n])
        faces.append([o + i * n + n - 1, o + (i + 1) * n + n - 1, (i + 1) * n + n - 1, i * n + n - 1])
    for j in range(n - 1):
        faces.append([(k - 1) * n + j, (k - 1) * n + j + 1, o + (k - 1) * n + j + 1, o + (k - 1) * n + j])
    verts = np.array(verts)
    for f in faces:
        uvs.append([(0.5, 0.5)] * len(f))
    part_list.append(Part(name, verts, faces, uvs, material, rigid="head", subdivide=1))


def headwear(part_list, look):
    if look.get("headwear") == "cap":
        rim = lambda az: 96 + 6 * (1 - math.cos(math.radians(az))) / 2
        shell("Cap", HEAD_C + np.array([0, 0.012, -0.005]), HEAD_R * 1.07, rim, "cap", part_list, thickness=0.012)
        brim("CapBrim", HEAD_C + np.array([0, 0.012, -0.005]), HEAD_R * 1.07, 62, rim, 0.17, 0.05, "kit_brim", part_list)
        v, f, uv = ellipsoid(HEAD_C + np.array([0, HEAD_R[1] * 1.07 + 0.01, -0.005]), (0.022, 0.012, 0.022), n=12, m=6)
        part_list.append(Part("CapButton", v, f, uv, "kit", rigid="head"))
        return
    flap = 1.0 if look.get("flap", "left") == "left" else -1.0

    def rim(az):
        a = math.radians(az)
        front = (1 + math.cos(a)) / 2  # 1 at the front, 0 at the back
        side = math.sin(a) * flap       # 1 on the flap side
        polar = 77 + (1 - front) * 33
        if side > 0:
            polar += 34 * max(0.0, side) ** 2 * (1 - 0.5 * front)
        return polar
    centre = HEAD_C + np.array([0, 0.012, -0.008])
    shell("Helmet", centre, HEAD_R * np.array([1.085, 1.075, 1.09]), rim, "helmet", part_list, thickness=0.026)
    brim("Visor", centre, HEAD_R * np.array([1.085, 1.075, 1.09]), 50, rim, 0.075, 0.018, "helmet_visor", part_list,
         thickness=0.016)


def bat(part_list):
    profile = [(0.0, 0.034), (0.012, 0.036), (0.03, 0.02), (0.08, 0.018), (0.35, 0.020), (0.55, 0.027),
               (0.75, 0.040), (0.95, 0.046), (1.08, 0.046), (1.11, 0.040), (1.12, 0.02)]
    pts = [np.array([0, y, 0]) for y, _ in profile]
    verts, faces, uvs = tube(pts, [r for _, r in profile], n=20, up=(0, 0, 1.0))
    for f in uvs:
        pass
    # u, v: v along the bat (tape band below 0.32 of the length).
    uvs = [[(uv[0], verts_y / sdrig.BAT_LENGTH) for uv, verts_y in zip(face_uv, [verts[k][1] for k in face])]
           for face_uv, face in zip(uvs, faces)]
    return Part("Bat", verts, faces, uvs, "bat", rigid="bat", subdivide=1)


def catcher_gear(part_list):
    rings = [(0.84, 0.172, 0.15, 0.02), (0.95, 0.19, 0.162, 0.03), (1.06, 0.205, 0.165, 0.035),
             (1.16, 0.205, 0.155, 0.03), (1.24, 0.15, 0.13, 0.02), (1.29, 0.09, 0.10, 0.02)]
    centres = [np.array([0, y, z]) for y, _, _, z in rings]
    verts, faces, uvs = loft(centres, [np.array([1.0, 0, 0])] * len(rings), [np.array([0, 0, 1.0])] * len(rings),
                             [r[1] for r in rings], [r[2] for r in rings], n=36, power=2.6)
    part_list.append(Part("ChestProtector", verts, faces, uvs, "kit_gloss", ["hips", "spine", "chest"]))
    for side in ("L", "R"):
        knee, ankle = sdrig.REST["shin." + side], sdrig.REST["foot." + side]
        pts = [knee + (ankle - knee) * t + np.array([0, 0, 0.07]) for t in np.linspace(-0.12, 0.85, 6)]
        verts, faces, uvs = tube(pts, [0.07, 0.085, 0.084, 0.08, 0.075, 0.07], n=18, flatten=0.8)
        part_list.append(Part("ShinGuard" + side, verts, faces, uvs, "kit_gloss", rigid="shin." + side))
    # Mask: a dark grill frame over the face.
    v, f, uv = ellipsoid(HEAD_C + np.array([0, -0.04, 0.2]), (0.2, 0.22, 0.1), n=24, m=12, power=2.4)
    part_list.append(Part("Mask", v, f, uv, "grill", rigid="head"))


def build_parts(look, seed=3):
    rng = np.random.default_rng(seed)
    parts = [torso()]
    sleeves(parts)
    arms(parts, look)
    hands(parts, look)
    pants(parts)
    belt(parts)
    shoes(parts)
    neck(parts)
    head(parts, look)
    hair(parts, look, rng)
    headwear(parts, look)
    if look.get("catcher_gear"):
        catcher_gear(parts)
    if look.get("uniform") == "umpire":
        for part in parts:
            if part.material in ("jersey", "sleeve"):
                part.material = "kit"
            elif part.material in ("pants", "pants_plain"):
                part.material = "umpire_pants"
    if look.get("bat"):
        parts.append(bat(None))
    return parts


# --- Textures -----------------------------------------------------------------------------------------------------

def _font(size):
    return ImageFont.truetype(FONT, size)


def _fabric(size, base, rng, amount=6):
    w, h = size
    img = np.ones((h, w, 3)) * np.array(base, float)
    noise = rng.normal(0, amount, (h // 4, w // 4))
    noise = np.array(Image.fromarray(noise.astype(np.float32)).resize((w, h), Image.BILINEAR))
    img += noise[..., None]
    return img


def hex_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def paint_textures(out_dir, look, seed=5):
    os.makedirs(out_dir, exist_ok=True)
    rng = np.random.default_rng(seed)
    kit = hex_rgb(KIT_GREY)
    paths = {}
    # Jersey: u around the body from the left side (0) to the front (0.25), right (0.5), back (0.75); v up.
    w, h = 2048, 1024
    alb = Image.fromarray(np.clip(_fabric((w, h), hex_rgb(JERSEY), rng), 0, 255).astype(np.uint8))
    mask = Image.new("L", (w, h), 0)
    da, dm = ImageDraw.Draw(alb), ImageDraw.Draw(mask)

    def line(points, width):
        da.line(points, fill=kit, width=width)
        dm.line(points, fill=255, width=width)

    def vy(v):
        return h - v * h
    # Placket piping (front centre), collar, side panels.
    for x in (0.25 * w - 22, 0.25 * w + 22):
        line([(x, vy(0.0)), (x, vy(0.93))], 9)
    for u in (0.0, 0.5, 1.0):
        line([(u * w, vy(0.0)), (u * w, vy(0.84))], 12)
    line([(0, vy(0.985)), (w, vy(0.985))], 22)
    # Buttons.
    for v in np.linspace(0.2, 0.82, 5):
        da.ellipse([0.25 * w - 8, vy(v) - 8, 0.25 * w + 8, vy(v) + 8], fill=(205, 208, 214))
    # Chest mark "PB" (the club mark area; tinted with the team colour).
    font = _font(150)
    # (Painted mirrored, then flipped: the loft's u runs clockwise seen from outside.)
    da.text((0.75 * w + 70, vy(0.70)), "PB", font=font, fill=kit, anchor="lm", stroke_width=4, stroke_fill=kit)
    dm.text((0.75 * w + 70, vy(0.70)), "PB", font=font, fill=255, anchor="lm", stroke_width=4, stroke_fill=255)
    # Back number.
    font = _font(330)
    da.text((0.25 * w, vy(0.58)), look["number"], font=font, fill=kit, anchor="mm", stroke_width=6, stroke_fill=kit)
    dm.text((0.25 * w, vy(0.58)), look["number"], font=font, fill=255, anchor="mm", stroke_width=6, stroke_fill=255)
    alb = alb.filter(ImageFilter.GaussianBlur(0.8)).transpose(Image.FLIP_LEFT_RIGHT)
    mask = mask.filter(ImageFilter.GaussianBlur(0.8)).transpose(Image.FLIP_LEFT_RIGHT)
    alb.save(os.path.join(out_dir, "jersey.png"))
    mask.save(os.path.join(out_dir, "jersey_mask.png"))
    paths["jersey"] = ("jersey.png", "jersey_mask.png")
    # Sleeve: hem piping at the end (v = 1).
    w, h = 512, 256
    alb = Image.fromarray(np.clip(_fabric((w, h), hex_rgb(JERSEY), rng), 0, 255).astype(np.uint8))
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(alb).rectangle([0, 0, w, 26], fill=kit)
    ImageDraw.Draw(mask).rectangle([0, 0, w, 26], fill=255)
    alb.save(os.path.join(out_dir, "sleeve.png"))
    mask.save(os.path.join(out_dir, "sleeve_mask.png"))
    # Pants: stripe on the outside (u = 0 / 1).
    w, h = 512, 512
    alb = Image.fromarray(np.clip(_fabric((w, h), hex_rgb(PANTS), rng), 0, 255).astype(np.uint8))
    mask = Image.new("L", (w, h), 0)
    for x0, x1 in ((0, 18), (w - 18, w)):
        ImageDraw.Draw(alb).rectangle([x0, 0, x1, h], fill=kit)
        ImageDraw.Draw(mask).rectangle([x0, 0, x1, h], fill=255)
    alb.save(os.path.join(out_dir, "pants.png"))
    mask.save(os.path.join(out_dir, "pants_mask.png"))
    # Helmet / cap logo: front (u 0 / 1 wraps at the back, the front is u = 0).
    w, h = 1024, 512
    for name, v in (("helmet", 0.80), ("cap", 0.77)):
        alb = Image.new("RGB", (w, h), kit)
        mask = Image.new("L", (w, h), 255)
        font = _font(96 if name == "helmet" else 104)
        ImageDraw.Draw(alb).text((w / 2, h - v * h), "PB", font=font, fill=(244, 244, 246), anchor="mm")
        ImageDraw.Draw(mask).text((w / 2, h - v * h), "PB", font=font, fill=0, anchor="mm")
        if name == "cap":
            for u in np.linspace(0, 1, 7)[1:-1]:
                ImageDraw.Draw(alb).line([(u * w, 0), (u * w, h * 0.6)], fill=tuple(int(c * 0.8) for c in kit), width=3)
        alb.save(os.path.join(out_dir, name + ".png"))
        mask.save(os.path.join(out_dir, name + "_mask.png"))
    paint_face(os.path.join(out_dir, "face.png"), look)
    return paths


def paint_face(path, look, size=1024):
    """Anime face on a front projection of the head: 0.62 units wide, centred on the head centre."""
    s = size
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    def px(x, y):  # head-local units -> pixels
        return (s / 2 + x / 0.62 * s, s / 2 - y / 0.62 * s)
    iris = hex_rgb(look["eyes"])
    sharp = look.get("face", "sharp") == "sharp"
    for sign in (1, -1):
        cx, cy = 0.100 * sign, -0.050
        ew, eh = 0.062, (0.071 if sharp else 0.079)
        # White.
        x0, y0 = px(cx - ew, cy + eh)
        x1, y1 = px(cx + ew, cy - eh)
        d.ellipse([x0, y0, x1, y1], fill=(250, 248, 246, 255))
        # Iris and pupil.
        ix0, iy0 = px(cx - ew * 0.78, cy + eh * 0.95)
        ix1, iy1 = px(cx + ew * 0.78, cy - eh * 1.0)
        d.ellipse([ix0, iy0, ix1, iy1], fill=iris + (255,))
        dark = tuple(int(c * 0.45) for c in iris)
        d.ellipse([ix0, iy0, ix1, (iy0 + iy1) / 2 + 6], fill=dark + (255,))
        d.ellipse([ix0 + 6, (iy0 + iy1) / 2 - 4, ix1 - 6, iy1 - 2], fill=tuple(min(255, int(c * 1.25)) for c in iris) + (255,))
        p0, p1 = px(cx - ew * 0.36, cy + eh * 0.4), px(cx + ew * 0.36, cy - eh * 0.5)
        d.ellipse([p0[0], p0[1], p1[0], p1[1]], fill=(28, 16, 14, 255))
        # Highlights.
        h0 = px(cx - ew * 0.45 * sign + 0.008, cy + eh * 0.55)
        d.ellipse([h0[0] - 13, h0[1] - 13, h0[0] + 13, h0[1] + 13], fill=(255, 255, 255, 255))
        h1 = px(cx + ew * 0.32 * sign, cy - eh * 0.5)
        d.ellipse([h1[0] - 6, h1[1] - 6, h1[0] + 6, h1[1] + 6], fill=(255, 255, 255, 230))
        # Upper lash line: thick, winged to the outside; a thin lower line.
        lash = [px(cx - ew * 1.05 * sign, cy + eh * (0.45 if sharp else 0.6)), px(cx - ew * 0.3 * sign, cy + eh * 1.08),
                px(cx + ew * 0.5 * sign, cy + eh * 1.02), px(cx + ew * 1.2 * sign, cy + eh * 0.55)]
        d.line(lash, fill=(30, 22, 24, 255), width=15, joint="curve")
        wing = [px(cx + ew * 1.05 * sign, cy + eh * 0.65), px(cx + ew * 1.32 * sign, cy + eh * 0.95)]
        d.line(wing, fill=(30, 22, 24, 255), width=8)
        low = [px(cx - ew * 0.6 * sign, cy - eh * 0.95), px(cx + ew * 0.7 * sign, cy - eh * 0.9)]
        d.line(low, fill=(90, 60, 55, 200), width=4)
        # Brows: straight, slightly angled down to the centre (determined).
        b0 = px(cx - ew * 0.9 * sign, cy + eh * 1.75 - (0.012 if sharp else 0))
        b1 = px(cx + ew * 1.05 * sign, cy + eh * 1.95)
        d.line([b0, b1], fill=(48, 36, 38, 255), width=13)
        # Blush.
    blush = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    bd = ImageDraw.Draw(blush)
    for sign in (1, -1):
        c = px(0.14 * sign, -0.148)
        bd.ellipse([c[0] - 40, c[1] - 18, c[0] + 40, c[1] + 18], fill=(240, 120, 110, 70))
    blush = blush.filter(ImageFilter.GaussianBlur(10))
    img = Image.alpha_composite(blush, img)
    d = ImageDraw.Draw(img)
    # Nose hint and mouth.
    n0 = px(0.0, -0.132)
    d.line([(n0[0] - 3, n0[1]), (n0[0] + 4, n0[1] + 6)], fill=(205, 140, 120, 200), width=4)
    m0, m1 = px(-0.026, -0.188), px(0.026, -0.188)
    d.line([m0, ((m0[0] + m1[0]) / 2, m0[1] + 4), m1], fill=(120, 60, 58, 255), width=6, joint="curve")
    img.save(path)


# --- Blender objects, materials and skinning ---------------------------------------------------------------------

class Character:
    def __init__(self, look=None, work_dir=None, shading=None, name="Player", collection=None):
        self.look = dict(LOOK)
        self.look.update(look or {})
        self.name = name
        self.work = work_dir or os.path.join(HERE, "..", "..", ".v2work")
        self.tex = os.path.join(self.work, "character_" + name)
        paint_textures(self.tex, self.look)
        self.shading = shading
        self.col = collection or ballpark.collection(name)
        self.materials = {}
        self.masks = {}
        self.objects = []
        self.parts = build_parts(self.look)
        self._make_materials()
        for part in self.parts:
            self._make_object(part)
        self.world = np.eye(4)

    # Materials ------------------------------------------------------------------------------------------------
    def _tex_node(self, mat, file, colour=True):
        node = mat.node_tree.nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(os.path.join(self.tex, file), check_existing=True)
        if not colour:
            node.image.colorspace_settings.name = "Non-Color"
        node.extension = "REPEAT"
        return node

    def _principled(self, name, colour=None, roughness=0.7, sheen=0.0, coat=0.0, sss=0.0, specular=0.5, tex=None,
                    bump=0.0, coat_roughness=0.08, cloth=0.0):
        """cloth > 0 adds a woven micro bump and soft large wrinkles (matte fabric) on top of the fine noise bump."""
        mat = bpy.data.materials.new(self.name + "_" + name)
        mat.use_nodes = True
        nodes, links = mat.node_tree.nodes, mat.node_tree.links
        bsdf = nodes.get("Principled BSDF")
        if colour is not None:
            bsdf.inputs["Base Color"].default_value = ballpark.srgb(colour)
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Sheen Weight"].default_value = sheen
        bsdf.inputs["Sheen Roughness"].default_value = 0.6
        bsdf.inputs["Coat Weight"].default_value = coat
        bsdf.inputs["Coat Roughness"].default_value = coat_roughness
        bsdf.inputs["Specular IOR Level"].default_value = specular
        if sss > 0:
            bsdf.inputs["Subsurface Weight"].default_value = sss
            bsdf.inputs["Subsurface Radius"].default_value = (0.9, 0.45, 0.3)
            bsdf.inputs["Subsurface Scale"].default_value = 0.03
        if tex:
            t = self._tex_node(mat, tex)
            links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
        if bump > 0:
            noise = nodes.new("ShaderNodeTexNoise")
            noise.inputs["Scale"].default_value = 180.0
            noise.inputs["Detail"].default_value = 4.0
            b = nodes.new("ShaderNodeBump")
            b.inputs["Strength"].default_value = bump
            b.inputs["Distance"].default_value = 0.002
            links.new(noise.outputs["Fac"], b.inputs["Height"])
            links.new(b.outputs["Normal"], bsdf.inputs["Normal"])
        if cloth > 0:
            # Twill: two crossed fine wave bands; wrinkles: a stretched, distorted low-frequency noise.
            coord = nodes.new("ShaderNodeTexCoord")
            weave = []
            for axis in ("X", "Y"):
                w = nodes.new("ShaderNodeTexWave")
                w.bands_direction = axis
                w.inputs["Scale"].default_value = 260.0
                w.inputs["Distortion"].default_value = 1.5
                links.new(coord.outputs["Object"], w.inputs["Vector"])
                weave.append(w)
            mul = nodes.new("ShaderNodeMath")
            mul.operation = "MULTIPLY"
            links.new(weave[0].outputs["Fac"], mul.inputs[0])
            links.new(weave[1].outputs["Fac"], mul.inputs[1])
            fine = nodes.new("ShaderNodeBump")
            fine.inputs["Strength"].default_value = 0.18 * cloth
            fine.inputs["Distance"].default_value = 0.001
            links.new(mul.outputs[0], fine.inputs["Height"])
            if bump > 0:
                links.new(b.outputs["Normal"], fine.inputs["Normal"])
            wrinkle = nodes.new("ShaderNodeTexNoise")
            wrinkle.inputs["Scale"].default_value = 7.0
            wrinkle.inputs["Detail"].default_value = 2.0
            wrinkle.inputs["Distortion"].default_value = 1.8
            links.new(coord.outputs["Object"], wrinkle.inputs["Vector"])
            big = nodes.new("ShaderNodeBump")
            big.inputs["Strength"].default_value = 0.35 * cloth
            big.inputs["Distance"].default_value = 0.02
            links.new(wrinkle.outputs["Fac"], big.inputs["Height"])
            links.new(fine.outputs["Normal"], big.inputs["Normal"])
            links.new(big.outputs["Normal"], bsdf.inputs["Normal"])
        return mat

    def _mask_mat(self, name, colour=None, tex=None, invert=False, other=(0, 0, 0)):
        """Flat emission of the mask colour (or a texture-driven mix) for the mask render."""
        mat = bpy.data.materials.new(self.name + "_mask_" + name)
        mat.use_nodes = True
        nodes, links = mat.node_tree.nodes, mat.node_tree.links
        for node in list(nodes):
            if node.type != "OUTPUT_MATERIAL":
                nodes.remove(node)
        emit = nodes.new("ShaderNodeEmission")
        emit.inputs["Strength"].default_value = 1.0
        if tex:
            t = self._tex_node(mat, tex, colour=False)
            mix = nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.inputs["A"].default_value = tuple(other) + (1,)
            mix.inputs["B"].default_value = tuple(colour) + (1,)
            fac = t.outputs["Color"]
            if invert:
                inv = nodes.new("ShaderNodeMath")
                inv.operation = "SUBTRACT"
                inv.inputs[0].default_value = 1.0
                links.new(t.outputs["Color"], inv.inputs[1])
                fac = inv.outputs[0]
            links.new(fac, mix.inputs["Factor"])
            links.new(mix.outputs["Result"], emit.inputs["Color"])
        else:
            emit.inputs["Color"].default_value = tuple(colour) + (1,)
        links.new(emit.outputs[0], nodes["Material Output"].inputs["Surface"])
        return mat

    def _make_materials(self):
        L = self.look
        m, k = self.materials, self.masks
        m["jersey"] = self._principled("jersey", roughness=0.9, sheen=0.55, specular=0.3, tex="jersey.png", bump=0.08, cloth=1.0)
        k["jersey"] = self._mask_mat("jersey", MASK["kit"], tex="jersey_mask.png")
        m["sleeve"] = self._principled("sleeve", roughness=0.9, sheen=0.55, specular=0.3, tex="sleeve.png", bump=0.08, cloth=1.0)
        k["sleeve"] = self._mask_mat("sleeve", MASK["kit"], tex="sleeve_mask.png")
        m["pants"] = self._principled("pants", roughness=0.9, sheen=0.5, specular=0.3, tex="pants.png", bump=0.08, cloth=1.0)
        k["pants"] = self._mask_mat("pants", MASK["kit"], tex="pants_mask.png")
        m["pants_plain"] = self._principled("pants_plain", PANTS, roughness=0.9, sheen=0.5, specular=0.3, bump=0.08, cloth=1.0)
        k["pants_plain"] = self._mask_mat("pants_plain", MASK["none"])
        m["undershirt"] = self._principled("undershirt", KIT_GREY, roughness=0.85, sheen=0.6, specular=0.3, bump=0.06, cloth=0.7)
        k["undershirt"] = self._mask_mat("undershirt", MASK["kit"])
        m["kit"] = self._principled("kit", KIT_GREY, roughness=0.82, sheen=0.4, specular=0.35)
        k["kit"] = self._mask_mat("kit", MASK["kit"])
        m["kit_gloss"] = self._principled("kit_gloss", KIT_GREY, roughness=0.55, coat=0.1, coat_roughness=0.35, bump=0.04)
        k["kit_gloss"] = self._mask_mat("kit_gloss", MASK["kit"])
        m["kit_shoe"] = self._principled("kit_shoe", KIT_GREY, roughness=0.6, coat=0.08, coat_roughness=0.35, bump=0.05)
        k["kit_shoe"] = self._mask_mat("kit_shoe", MASK["kit"])
        m["kit_brim"] = self._principled("kit_brim", KIT_GREY, roughness=0.62, sheen=0.3)
        k["kit_brim"] = self._mask_mat("kit_brim", MASK["kit"])
        m["helmet"] = self._principled("helmet", roughness=0.52, coat=0.12, coat_roughness=0.32, specular=0.4, tex="helmet.png", bump=0.03)
        k["helmet"] = self._mask_mat("helmet", MASK["kit"], tex="helmet_mask.png")
        m["helmet_visor"] = self._principled("helmet_visor", KIT_GREY, roughness=0.5, coat=0.12, coat_roughness=0.32, specular=0.4)
        k["helmet_visor"] = self._mask_mat("helmet_visor", MASK["kit"])
        m["cap"] = self._principled("cap", roughness=0.68, sheen=0.4, tex="cap.png", bump=0.05)
        k["cap"] = self._mask_mat("cap", MASK["kit"], tex="cap_mask.png")
        m["glove"] = self._principled("glove", "#f2f1ee", roughness=0.55, sheen=0.2, bump=0.15)
        k["glove"] = self._mask_mat("glove", MASK["none"])
        m["belt"] = self._principled("belt", "#1d1d22", roughness=0.6, coat=0.05)
        k["belt"] = self._mask_mat("belt", MASK["none"])
        m["metal"] = self._principled("metal", "#c9ccd2", roughness=0.25, specular=1.0)
        k["metal"] = self._mask_mat("metal", MASK["none"])
        m["sole"] = self._principled("sole", "#f3f3f1", roughness=0.6)
        k["sole"] = self._mask_mat("sole", MASK["none"])
        m["leather"] = self._principled("leather", "#7b4a25", roughness=0.45, coat=0.25, bump=0.2)
        k["leather"] = self._mask_mat("leather", MASK["none"])
        m["leather_dark"] = self._principled("leather_dark", "#4f2d16", roughness=0.5, bump=0.2)
        k["leather_dark"] = self._mask_mat("leather_dark", MASK["none"])
        m["grill"] = self._principled("grill", "#2a2d33", roughness=0.35, coat=0.4)
        k["grill"] = self._mask_mat("grill", MASK["none"])
        m["umpire_pants"] = self._principled("umpire_pants", "#59616e", roughness=0.75, sheen=0.3, bump=0.06)
        k["umpire_pants"] = self._mask_mat("umpire_pants", MASK["none"])
        m["bat"] = self._bat_material()
        k["bat"] = self._mask_mat("bat", MASK["none"])
        m["hair"] = self._principled("hair", L["hair"], roughness=0.42, sheen=0.4, specular=0.6)
        k["hair"] = self._mask_mat("hair", MASK["hair"])
        m["skin"] = self._principled("skin", L["skin"], roughness=0.5, sss=0.25, specular=0.35)
        k["skin"] = self._mask_mat("skin", MASK["skin"])
        m["face"] = self._face_material()
        k["face"] = self._mask_mat("face", MASK["skin"], tex="face.png", other=(0, 0, 0))

    def _bat_material(self):
        mat = self._principled("bat", "#2b2421", roughness=0.42, coat=0.35, coat_roughness=0.2)
        nodes, links = mat.node_tree.nodes, mat.node_tree.links
        bsdf = nodes.get("Principled BSDF")
        uv = nodes.new("ShaderNodeTexCoord")
        sep = nodes.new("ShaderNodeSeparateXYZ")
        links.new(uv.outputs["UV"], sep.inputs[0])
        step = nodes.new("ShaderNodeMath")
        step.operation = "LESS_THAN"
        step.inputs[1].default_value = 0.3
        links.new(sep.outputs["Y"], step.inputs[0])
        mix = nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.inputs["A"].default_value = ballpark.srgb("#2b2421")
        mix.inputs["B"].default_value = ballpark.srgb("#e9e6df")
        links.new(step.outputs[0], mix.inputs["Factor"])
        links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
        return mat

    def _face_material(self):
        mat = self._principled("face", self.look["skin"], roughness=0.5, sss=0.25, specular=0.35)
        nodes, links = mat.node_tree.nodes, mat.node_tree.links
        bsdf = nodes.get("Principled BSDF")
        t = self._tex_node(mat, "face.png")
        t.extension = "CLIP"
        # Only the front of the head shows the paint (the projection passes through to the back).
        geo = nodes.new("ShaderNodeAttribute")
        geo.attribute_name = "front"
        gate = nodes.new("ShaderNodeMath")
        gate.operation = "MULTIPLY"
        links.new(t.outputs["Alpha"], gate.inputs[0])
        links.new(geo.outputs["Fac"], gate.inputs[1])
        mix = nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.inputs["A"].default_value = ballpark.srgb(self.look["skin"])
        links.new(gate.outputs[0], mix.inputs["Factor"])
        links.new(t.outputs["Color"], mix.inputs["B"])
        links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
        # The eyes are glossier than the skin.
        rough = nodes.new("ShaderNodeMapRange")
        rough.inputs["To Min"].default_value = 0.5
        rough.inputs["To Max"].default_value = 0.12
        links.new(gate.outputs[0], rough.inputs["Value"])
        links.new(rough.outputs["Result"], bsdf.inputs["Roughness"])
        return mat

    # Objects --------------------------------------------------------------------------------------------------
    def _make_object(self, part):
        mesh = bpy.data.meshes.new(self.name + "_" + part.name)
        verts_b = part.verts @ G2B.T
        mesh.from_pydata(verts_b.tolist(), [], part.faces)
        if part.uvs is not None:
            layer = mesh.uv_layers.new(name="UVMap")
            flat = [uv for face in part.uvs for uv in face]
            layer.data.foreach_set("uv", np.asarray(flat, np.float32).ravel())
        mesh.update()
        obj = bpy.data.objects.new(self.name + "_" + part.name, mesh)
        self.col.objects.link(obj)
        if part.subdivide:
            mod = obj.modifiers.new("Subdiv", "SUBSURF")
            mod.levels = part.subdivide
            mod.render_levels = part.subdivide
            depsgraph = bpy.context.evaluated_depsgraph_get()
            evaluated = obj.evaluated_get(depsgraph)
            new_mesh = bpy.data.meshes.new_from_object(evaluated)
            obj.modifiers.clear()
            old = obj.data
            obj.data = new_mesh
            bpy.data.meshes.remove(old)
            mesh = new_mesh
        if part.smooth:
            mesh.shade_smooth()
        obj.data.materials.append(self.materials[part.material])
        count = len(mesh.vertices)
        co = np.empty(count * 3, np.float32)
        mesh.vertices.foreach_get("co", co)
        rest = co.reshape(-1, 3).astype(float) @ G2B  # back to the solver frame
        if part.material == "face":
            normals = np.empty(count * 3, np.float32)
            mesh.vertices.foreach_get("normal", normals)
            nz = (normals.reshape(-1, 3) @ G2B)[:, 2]
            front = np.clip((nz - 0.15) / 0.35, 0, 1).astype(np.float32)
            attr = mesh.attributes.new("front", "FLOAT", "POINT")
            attr.data.foreach_set("value", front)
        obj["part"] = part.name
        self.objects.append({"obj": obj, "part": part, "rest": rest, "weights": self._weights(part, rest)})

    def _weights(self, part, rest):
        if part.rigid:
            return None
        bones = part.bones
        heads = np.array([sdrig.REST[b] for b in bones])
        tails = np.array([sdrig.tail(b) for b in bones])
        seg = tails - heads
        rel = rest[:, None, :] - heads[None]
        t = np.clip((rel * seg[None]).sum(-1) / (seg * seg).sum(-1)[None], 0, 1)
        closest = heads[None] + t[..., None] * seg[None]
        dist = np.linalg.norm(rest[:, None, :] - closest, axis=-1)
        bias = np.array([part.weight_bias.get(b, 1.0) for b in bones])
        w = bias[None] / (dist + 0.03) ** 5
        w /= w.sum(axis=1, keepdims=True)
        return w

    # Posing ---------------------------------------------------------------------------------------------------
    def place(self, position, yaw_degrees, scale=1.0):
        """World placement: solver origin at `position` (metres, Blender), turned by yaw about Z."""
        a = math.radians(yaw_degrees)
        rot = np.array([[math.cos(a), -math.sin(a), 0], [math.sin(a), math.cos(a), 0], [0, 0, 1]])
        self.world = np.eye(4)
        self.world[:3, :3] = rot @ G2B * SCALE * scale
        self.world[:3, 3] = position

    def to_world(self, point):
        return self.world[:3, :3] @ np.asarray(point, float) + self.world[:3, 3]

    def pose(self, globals_, anchors):
        bat_rot = sdrig.shortest_arc(np.array([0, 1.0, 0]), anchors["bat_dir"]) if anchors.get("bat") else None
        mats = {}
        for b in sdrig.BONES:
            r, head = globals_.get(b, (np.eye(3), sdrig.REST[b]))
            mats[b] = (r, head - r @ sdrig.REST[b])
        if bat_rot is not None:
            mats["bat"] = (bat_rot, anchors["knob"])
        for entry in self.objects:
            part, rest, obj = entry["part"], entry["rest"], entry["obj"]
            if part.rigid == "bat":
                obj.hide_render = bat_rot is None
                if bat_rot is None:
                    continue
            if part.rigid:
                r, t = mats[part.rigid]
                posed = rest @ r.T + t
            else:
                posed = np.zeros_like(rest)
                for k, b in enumerate(part.bones):
                    r, t = mats[b]
                    posed += entry["weights"][:, k:k + 1] * (rest @ r.T + t)
            world = posed @ self.world[:3, :3].T + self.world[:3, 3]
            obj.data.vertices.foreach_set("co", world.astype(np.float32).ravel())
            obj.data.update()

    def set_mask_mode(self, on):
        for entry in self.objects:
            obj, part = entry["obj"], entry["part"]
            obj.data.materials[0] = (self.masks if on else self.materials)[part.material]

    def render_mask(self, scene, path, samples=6):
        """Renders the mask pass (R kit, G skin, B hair) of the current pose to `path`, then restores the scene."""
        saved = (scene.view_settings.view_transform, scene.view_settings.look, scene.cycles.samples,
                 scene.cycles.use_denoising, scene.render.filepath)
        catchers = [o for o in scene.objects if o.is_shadow_catcher and not o.hide_render]
        for o in catchers:
            o.hide_render = True
        self.set_mask_mode(True)
        scene.view_settings.view_transform = "Standard"
        scene.view_settings.look = "None"
        scene.cycles.samples = samples
        scene.cycles.use_denoising = False
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        self.set_mask_mode(False)
        for o in catchers:
            o.hide_render = False
        scene.view_settings.view_transform, scene.view_settings.look = saved[0], saved[1]
        scene.cycles.samples, scene.cycles.use_denoising, scene.render.filepath = saved[2], saved[3], saved[4]

    def hide(self, hidden=True):
        for entry in self.objects:
            entry["obj"].hide_render = hidden
