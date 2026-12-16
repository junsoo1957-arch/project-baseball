"""PB-VISUAL-002: SD skeleton, key sampler and pose solver (numpy, no Blender).

A port of the PB-3D-001 key sampler (sd_swing_keys.gd) and the PB-MOCAP-001 pose solver (sd_batter_model.gd apply())
so the captured swing and pitch (data/characters/mocap/*_game.json on the PB-MOCAP-001 branch, CMU subject 124) and
authored keys drive the new common character. Coordinates are the solver's own: metres of the model (about 2.0 tall),
+Y up, the character facing +Z, +X its left. Every bone's global transform is a rotation from the rest pose plus the
bone head's new position, so a rest-pose point p of bone b poses as R_b (p - REST_b) + head_b.
"""
import json
import math

import numpy as np

REST = {
    "hips": (0, 0.80, 0), "spine": (0, 0.92, -0.005), "chest": (0, 1.06, -0.01),
    "neck": (0, 1.29, -0.01), "head": (0, 1.37, 0.0),
    "upper_arm.L": (0.205, 1.19, -0.01), "forearm.L": (0.335, 1.0, 0.0),
    "hand.L": (0.44, 0.82, 0.03), "fist.L": (0.475, 0.765, 0.04),
    "thigh.L": (0.115, 0.74, 0.0), "shin.L": (0.14, 0.41, 0.02), "foot.L": (0.15, 0.085, 0.0),
    "toe.L": (0.15, 0.03, 0.15),
}
REST = {k: np.array(v, float) for k, v in REST.items()}
for _name in ["upper_arm", "forearm", "hand", "fist", "thigh", "shin", "foot", "toe"]:
    REST[_name + ".R"] = REST[_name + ".L"] * np.array([-1.0, 1, 1])

BONES = ["hips", "spine", "chest", "neck", "head",
         "upper_arm.L", "forearm.L", "hand.L", "upper_arm.R", "forearm.R", "hand.R",
         "thigh.L", "shin.L", "foot.L", "thigh.R", "shin.R", "foot.R"]
# Rest segments (head -> tail) used for skin weights.
TAILS = {"hips": "spine", "spine": "chest", "chest": "neck", "neck": "head",
         "upper_arm": "forearm", "forearm": "hand", "hand": "fist", "thigh": "shin", "shin": "foot", "foot": "toe"}

BAT_LENGTH = 1.12
SWEET = 0.78
LEAD_HAND = 0.07
TOP_HAND = 0.165

LENGTHS = {
    "upper": float(np.linalg.norm(REST["upper_arm.L"] - REST["forearm.L"])),
    "fore": float(np.linalg.norm(REST["forearm.L"] - REST["hand.L"])),
    "hand": float(np.linalg.norm(REST["hand.L"] - REST["fist.L"])),
    "thigh": float(np.linalg.norm(REST["thigh.L"] - REST["shin.L"])),
    "shin": float(np.linalg.norm(REST["shin.L"] - REST["foot.L"])),
}


def tail(bone):
    base, _, side = bone.partition(".")
    if base == "head":
        return REST["head"] + np.array([0, 0.5, 0])
    return REST[TAILS[base] + ("." + side if side else "")]


# Rotations (Godot conventions: Basis(axis, angle) is right-handed, columns are the axes).
def axis_angle(axis, angle):
    axis = np.asarray(axis, float)
    axis = axis / np.linalg.norm(axis)
    x, y, z = axis
    c, s = math.cos(angle), math.sin(angle)
    t = 1 - c
    return np.array([[t * x * x + c, t * x * y - s * z, t * x * z + s * y],
                     [t * x * y + s * z, t * y * y + c, t * y * z - s * x],
                     [t * x * z - s * y, t * y * z + s * x, t * z * z + c]])


def body_basis(yaw, lean=0.0, roll=0.0):
    return axis_angle((0, 1, 0), math.radians(-yaw)) @ axis_angle((1, 0, 0), math.radians(lean)) \
        @ axis_angle((0, 0, 1), math.radians(roll))


def to_quat(m):
    t = np.trace(m)
    if t > 0:
        s = math.sqrt(t + 1) * 2
        q = [0.25 * s, (m[2, 1] - m[1, 2]) / s, (m[0, 2] - m[2, 0]) / s, (m[1, 0] - m[0, 1]) / s]
    elif m[0, 0] > m[1, 1] and m[0, 0] > m[2, 2]:
        s = math.sqrt(1 + m[0, 0] - m[1, 1] - m[2, 2]) * 2
        q = [(m[2, 1] - m[1, 2]) / s, 0.25 * s, (m[0, 1] + m[1, 0]) / s, (m[0, 2] + m[2, 0]) / s]
    elif m[1, 1] > m[2, 2]:
        s = math.sqrt(1 + m[1, 1] - m[0, 0] - m[2, 2]) * 2
        q = [(m[0, 2] - m[2, 0]) / s, (m[0, 1] + m[1, 0]) / s, 0.25 * s, (m[1, 2] + m[2, 1]) / s]
    else:
        s = math.sqrt(1 + m[2, 2] - m[0, 0] - m[1, 1]) * 2
        q = [(m[1, 0] - m[0, 1]) / s, (m[0, 2] + m[2, 0]) / s, (m[1, 2] + m[2, 1]) / s, 0.25 * s]
    q = np.array(q)
    return q / np.linalg.norm(q)


def from_quat(q):
    w, x, y, z = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def slerp(a, b, t):
    qa, qb = to_quat(a), to_quat(b)
    d = float(np.dot(qa, qb))
    if d < 0:
        qb, d = -qb, -d
    if d > 0.9995:
        q = qa + (qb - qa) * t
    else:
        th = math.acos(d)
        q = (math.sin((1 - t) * th) * qa + math.sin(t * th) * qb) / math.sin(th)
    return from_quat(q / np.linalg.norm(q))


def shortest_arc(frm, to):
    frm = frm / np.linalg.norm(frm)
    to = to / np.linalg.norm(to)
    axis = np.cross(frm, to)
    s = np.linalg.norm(axis)
    c = float(np.dot(frm, to))
    if s < 1e-8:
        return np.eye(3) if c > 0 else axis_angle((1, 0, 0), math.pi)
    return axis_angle(axis, math.atan2(s, c))


def frame(direction, pole):
    y = direction / np.linalg.norm(direction)
    z = pole - y * np.dot(pole, y)
    if np.linalg.norm(z) < 1e-4:
        z = np.array([0, 0, 1.0]) - y * y[2]
    z = z / np.linalg.norm(z)
    return np.column_stack([np.cross(y, z), y, z])


def ik(root, target, first, second, pole):
    span = target - root
    distance = float(np.linalg.norm(span))
    reach = first + second
    if distance > reach:
        stretch = distance / reach
        first *= stretch
        second *= stretch
        distance = reach * stretch - 0.0001
    distance = max(distance, abs(first - second) + 0.001)
    direction = span / np.linalg.norm(span)
    along = (first * first - second * second + distance * distance) / (2 * distance)
    height = math.sqrt(max(first * first - along * along, 0.0))
    bend = pole - root
    bend = bend - direction * np.dot(bend, direction)
    bend = bend / max(np.linalg.norm(bend), 1e-9)
    return root + direction * along + bend * height, root + direction * distance


def w(v):
    return np.array([-float(v[0]), float(v[1]), float(v[2])])


def _limb(globals_, bone, frm, to, rest_pole, pole):
    base = bone.split(".")[0]
    rest_dir = (tail(base + ".L") - REST[base + ".L"]) * (np.array([1, 1, 1.0]) if bone.endswith(".L") else
                                                         np.array([-1, 1, 1.0]))
    globals_[bone] = (frame(to - frm, pole) @ frame(rest_dir, np.asarray(rest_pole, float)).T, frm)


def solve(p, grip_mode=None):
    """Global (rotation, head) per bone and anchor points for one sampled key pose."""
    g = {}
    anchors = {}
    pelvis = w(p["pelvis"])
    hips = body_basis(p["pelvis_yaw"], p["pelvis_lean"], p["pelvis_roll"])
    chest_b = body_basis(float(p["pelvis_yaw"]) + float(p.get("chest_yaw", 0)), p["chest_lean"], p["chest_roll"])
    head_b = body_basis(p["head_yaw"], p["head_pitch"], p.get("head_roll", 0.0))
    spine_b = slerp(hips, chest_b, 0.45)
    g["hips"] = (hips, pelvis)
    spine = pelvis + hips @ (REST["spine"] - REST["hips"])
    g["spine"] = (spine_b, spine)
    chest = spine + spine_b @ (REST["chest"] - REST["spine"])
    g["chest"] = (chest_b, chest)
    neck = chest + chest_b @ (REST["neck"] - REST["chest"])
    neck_b = slerp(chest_b, head_b, 0.5)
    g["neck"] = (neck_b, neck)
    head = neck + neck_b @ (REST["head"] - REST["neck"])
    g["head"] = (head_b, head)
    free_hands = "hand_l" in p and "hand_r" in p and "bat" not in p
    direction = np.array([0, 1.0, 0]) if free_hands else w(p["bat"]) / np.linalg.norm(w(p["bat"]))
    knob = np.zeros(3) if free_hands else w(p["grip"]) - direction * LEAD_HAND
    fists = {"L": w(p["hand_l"]), "R": w(p["hand_r"])} if free_hands else \
        {"L": knob + direction * LEAD_HAND, "R": knob + direction * TOP_HAND}
    if not free_hands and "hand_r" in p:
        fists["R"] = w(p["hand_r"])
    for side in ["L", "R"]:
        mirror = np.array([1.0 if side == "L" else -1.0, 1, 1])
        shoulder = chest + chest_b @ ((REST["upper_arm.L"] - REST["chest"]) * mirror)
        pole = shoulder + w(p["elbow_" + side.lower()])
        elbow, fist = ik(shoulder, fists[side], LENGTHS["upper"], LENGTHS["fore"] + LENGTHS["hand"], pole)
        wrist = elbow + (fist - elbow) / np.linalg.norm(fist - elbow) * LENGTHS["fore"]
        bend = elbow - (shoulder + fist) * 0.5
        if np.linalg.norm(bend) < 0.01:
            bend = pole - shoulder
        _limb(g, "upper_arm." + side, shoulder, elbow, (0, 0, -1), bend)
        _limb(g, "forearm." + side, elbow, wrist, (0, 0, -1), bend)
        _limb(g, "hand." + side, wrist, fist, (0, 0, -1), bend)
        anchors["elbow_" + side.lower()] = elbow
        anchors["hand_" + side.lower()] = fist
    feet = {"L": p["front_foot"], "R": p["back_foot"]}
    yaws = {"L": p["front_yaw"], "R": p["back_yaw"]}
    heels = {"L": p["front_heel"], "R": p["back_heel"]}
    for side in ["L", "R"]:
        sign = 1.0 if side == "L" else -1.0
        hip = pelvis + hips @ ((REST["thigh.L"] - REST["hips"]) * np.array([sign, 1, 1]))
        foot_b = body_basis(yaws[side]) @ axis_angle((1, 0, 0), math.radians(-float(heels[side])))
        ball = w(feet[side]) + body_basis(yaws[side]) @ np.array([0, 0, 0.08])
        ankle = ball + foot_b @ np.array([0, 0.085, -0.08])
        knee_pole = (hip + ankle) * 0.5 + body_basis(yaws[side]) @ np.array([0.12 * sign, 0, 0.5]) \
            + w(p.get("knee_" + side.lower(), [0, 0, 0]))
        knee, _ = ik(hip, ankle, LENGTHS["thigh"], LENGTHS["shin"], knee_pole)
        bend = knee - (hip + ankle) * 0.5
        if np.linalg.norm(bend) < 0.01:
            bend = knee_pole - hip
        _limb(g, "thigh." + side, hip, knee, (0, 0, 1), bend)
        _limb(g, "shin." + side, knee, ankle, (0, 0, 1), bend)
        g["foot." + side] = (foot_b, ankle)
        anchors["ankle_" + side.lower()] = ankle
        anchors["toe_" + side.lower()] = ankle + foot_b @ (REST["toe.L"] - REST["foot.L"])
    anchors.update({"knob": knob, "sweet": knob + direction * BAT_LENGTH * SWEET, "tip": knob + direction * BAT_LENGTH,
                    "pelvis": pelvis, "head": head, "bat_dir": direction, "bat": not free_hands})
    return g, anchors


def rest_pose():
    return {b: (np.eye(3), REST[b].copy()) for b in BONES}


# Key sampler (sd_swing_keys.gd).
class Keys:
    def __init__(self, data):
        if isinstance(data, str):
            data = json.load(open(data))
        self.data = data
        self.events = data.get("events", {})
        self.keys = []
        previous = {}
        for key in data["keys"]:
            full = dict(previous)
            full.update(key)
            self.keys.append(full)
            previous = full

    def length(self):
        return float(self.keys[-1]["t"])

    @staticmethod
    def _ease(kind, s):
        if kind == "in":
            return s ** 2.2
        if kind == "out":
            return 1 - (1 - s) ** 2.2
        if kind == "inout":
            return s * s * (3 - 2 * s)
        return s

    @staticmethod
    def _cr(p0, p1, p2, p3, s):
        return 0.5 * ((2 * p1) + (-p0 + p2) * s + (2 * p0 - 5 * p1 + 4 * p2 - p3) * s * s
                      + (-p0 + 3 * p1 - 3 * p2 + p3) * s * s * s)

    def sample(self, t):
        t = min(max(t, 0.0), self.length())
        i = 0
        while i < len(self.keys) - 2 and t > float(self.keys[i + 1]["t"]):
            i += 1
        a, b = self.keys[i], self.keys[i + 1]
        before, after = self.keys[max(i - 1, 0)], self.keys[min(i + 2, len(self.keys) - 1)]
        span = float(b["t"]) - float(a["t"])
        raw = (t - float(a["t"])) / span if span > 0 else 0.0
        s = self._ease(str(a.get("ease", "inout")), min(max(raw, 0.0), 1.0))
        pose = {"t": t}
        for field, va in a.items():
            if field in ("t", "name", "ease", "ball"):
                continue
            vb = b.get(field, va)
            if field == "bat":
                fa = np.array(va, float) / np.linalg.norm(va)
                fb = np.array(vb, float) / np.linalg.norm(vb)
                d = min(max(float(np.dot(fa, fb)), -1.0), 1.0)
                if d > 0.9995:
                    v = fa + (fb - fa) * s
                else:
                    th = math.acos(d)
                    v = (math.sin((1 - s) * th) * fa + math.sin(s * th) * fb) / math.sin(th)
                pose[field] = list(v / np.linalg.norm(v))
            elif isinstance(va, list):
                pose[field] = [self._cr(float(before.get(field, va)[k]), float(va[k]), float(vb[k]),
                                        float(after.get(field, vb)[k]), s) for k in range(len(va))]
            else:
                pose[field] = self._cr(float(before.get(field, va)), float(va), float(vb),
                                       float(after.get(field, vb)), s)
        return pose


def blend(a, b, weight):
    s = weight * weight * (3 - 2 * weight)
    out = {}
    for field in set(a) | set(b):
        if field in ("t", "name", "ease"):
            continue
        if field not in b:
            out[field] = a[field]
        elif field not in a:
            out[field] = b[field]
        elif field == "bat":
            v = np.array(a[field]) * (1 - s) + np.array(b[field]) * s
            out[field] = list(v / np.linalg.norm(v))
        elif isinstance(a[field], list):
            out[field] = [float(x) * (1 - s) + float(y) * s for x, y in zip(a[field], b[field])]
        else:
            out[field] = float(a[field]) * (1 - s) + float(b[field]) * s
    return out
