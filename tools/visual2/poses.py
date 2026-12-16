"""PB-VISUAL-002 clip poses in the solver's key format (tools/visual2/sdrig.py).

The swing and the pitch come from the captured keys (tools/visual2/motion/, CMU subject 124 via PB-MOCAP-001); the
broadcast fielding clips (ready, run, catch, throw, crouch, umpire, lead, slump) are authored here as functions of
time. Clip names and lengths match data/characters/rig_clips.json so the broadcast stage keeps its timing.

Vectors are written in the solver frame (+X the player's left, +Y up, +Z forward) and stored with X negated, as
the key files do (sdrig.w() flips it back).
"""
import math
import os

import numpy as np

import sdrig

HERE = os.path.dirname(os.path.abspath(__file__))
SWING = os.path.join(HERE, "motion", "swing_124_07_game.json")
PITCH = os.path.join(HERE, "motion", "pitch_124_02_game.json")
VECTORS = ("pelvis", "hand_l", "hand_r", "elbow_l", "elbow_r", "front_foot", "back_foot", "knee_l", "knee_r",
           "grip", "bat")


def key(**fields):
    """A full key from solver-frame values (defaults: standing, facing +Z, hands at the sides)."""
    base = {
        "pelvis": (0, 0.79, 0), "pelvis_yaw": 0.0, "pelvis_lean": 0.0, "pelvis_roll": 0.0,
        "chest_yaw": 0.0, "chest_lean": 0.0, "chest_roll": 0.0, "head_yaw": 0.0, "head_pitch": 0.0, "head_roll": 0.0,
        "hand_l": (0.36, 0.74, 0.04), "hand_r": (-0.36, 0.74, 0.04),
        "elbow_l": (0.25, -0.1, -0.25), "elbow_r": (-0.25, -0.1, -0.25),
        "front_foot": (0.13, 0, 0), "back_foot": (-0.13, 0, 0), "front_yaw": 0.0, "back_yaw": 0.0,
        "front_heel": 0.0, "back_heel": 0.0, "knee_l": (0, 0, 0), "knee_r": (0, 0, 0),
    }
    base.update(fields)
    out = {}
    for name, value in base.items():
        if name in VECTORS:
            out[name] = [-float(value[0]), float(value[1]), float(value[2])]
        else:
            out[name] = float(value)
    return out


def lerp(a, b, s):
    return tuple(x + (y - x) * s for x, y in zip(a, b))


def smooth(s):
    s = min(max(s, 0.0), 1.0)
    return s * s * (3 - 2 * s)


def mix(pose_a, pose_b, s):
    return sdrig.blend(pose_a, pose_b, min(max(s, 0.0), 1.0))


_cache = {}


def keys(path):
    if path not in _cache:
        _cache[path] = sdrig.Keys(path)
    return _cache[path]


# --- Fielding ----------------------------------------------------------------------------------------------------

def ready(t, length=1.2):
    b = 0.012 * math.sin(2 * math.pi * t / length)
    return key(pelvis=(0, 0.64 + b, -0.04), pelvis_lean=22, chest_lean=14, head_pitch=-22,
               front_foot=(0.24, 0, 0.02), back_foot=(-0.24, 0, 0.0), front_yaw=-12, back_yaw=12,
               knee_l=(0.15, 0, 0.1), knee_r=(-0.15, 0, 0.1),
               hand_l=(0.13, 0.5 + b, 0.3), hand_r=(-0.12, 0.5 + b, 0.28),
               elbow_l=(0.25, -0.05, 0.0), elbow_r=(-0.25, -0.05, 0.0))


def idle(t, length=2.0):
    b = 0.006 * math.sin(2 * math.pi * t / length)
    return key(pelvis=(0, 0.785 + b, 0), head_pitch=-4, chest_lean=2 + 2 * math.sin(2 * math.pi * t / length))


def pitcher_set(t, length=2.0):
    b = 0.005 * math.sin(2 * math.pi * t / length)
    return key(pelvis=(0, 0.775 + b, 0), pelvis_yaw=-14, chest_yaw=8, head_yaw=10, chest_lean=4,
               front_foot=(0.15, 0, 0.03), back_foot=(-0.13, 0, -0.03), front_yaw=-10, back_yaw=-20,
               hand_l=(0.04, 0.98 + b, 0.2), hand_r=(-0.02, 0.97 + b, 0.2),
               elbow_l=(0.3, -0.1, 0.0), elbow_r=(-0.3, -0.1, 0.0))


def run(t, length=0.42, lean=14.0):
    ph = 2 * math.pi * t / length
    stride = 0.26
    lift = 0.13
    fz, bz = stride * math.sin(ph), -stride * math.sin(ph)
    fy, by = lift * max(0.0, math.cos(ph)) ** 2, lift * max(0.0, -math.cos(ph)) ** 2
    bob = 0.025 * abs(math.sin(ph))
    swing = 0.24 * math.sin(ph)
    return key(pelvis=(0, 0.72 + bob, 0.04), pelvis_lean=lean, chest_lean=6, pelvis_yaw=8 * math.sin(ph),
               chest_yaw=-14 * math.sin(ph), head_pitch=-6,
               front_foot=(0.11, fy, fz), back_foot=(-0.11, by, bz),
               front_heel=-25 * max(0.0, math.cos(ph)), back_heel=-25 * max(0.0, -math.cos(ph)),
               knee_l=(0, 0, 0.2), knee_r=(0, 0, 0.2),
               hand_l=(0.22, 0.86 + 0.06 * -math.sin(ph), 0.08 - swing), hand_r=(-0.22, 0.86 + 0.06 * math.sin(ph),
                                                                          0.08 + swing),
               elbow_l=(0.15, -0.15, -0.3), elbow_r=(-0.15, -0.15, -0.3))


def catch_fly(t, length=0.6, catch=0.42):
    start = ready(0)
    reach = key(pelvis=(0, 0.74, 0.02), pelvis_lean=6, chest_lean=-4, head_pitch=14,
                front_foot=(0.2, 0, 0.06), back_foot=(-0.2, 0, -0.04),
                hand_l=(0.12, 1.32, 0.3), hand_r=(-0.06, 1.18, 0.3),
                elbow_l=(0.3, 0.0, 0.0), elbow_r=(-0.3, 0.0, 0.0))
    settle = key(pelvis=(0, 0.72, 0.02), pelvis_lean=10, chest_lean=6, head_pitch=-6,
                 front_foot=(0.2, 0, 0.06), back_foot=(-0.2, 0, -0.04),
                 hand_l=(0.06, 0.96, 0.24), hand_r=(-0.02, 0.98, 0.24),
                 elbow_l=(0.3, -0.1, 0.0), elbow_r=(-0.3, -0.1, 0.0))
    if t < catch:
        return mix(start, reach, smooth(t / catch))
    return mix(reach, settle, smooth((t - catch) / (length - catch)))


def throw(t, length=0.7, release=0.4):
    cock = key(pelvis=(0, 0.74, -0.02), pelvis_yaw=-38, chest_yaw=-20, chest_lean=-4, head_yaw=30,
               front_foot=(0.12, 0.05, 0.16), back_foot=(-0.14, 0, -0.1), front_yaw=-30, back_yaw=-60,
               hand_l=(0.3, 1.12, 0.3), hand_r=(-0.34, 1.28, -0.28),
               elbow_l=(0.3, 0.0, 0.1), elbow_r=(-0.25, 0.1, -0.2))
    fire = key(pelvis=(0, 0.72, 0.12), pelvis_yaw=10, chest_yaw=18, chest_lean=18, head_pitch=-4,
               front_foot=(0.12, 0, 0.3), back_foot=(-0.14, 0.04, -0.12), front_yaw=-10, back_yaw=-40, back_heel=-30,
               hand_l=(0.28, 0.82, 0.1), hand_r=(-0.08, 1.2, 0.48),
               elbow_l=(0.3, -0.1, -0.2), elbow_r=(-0.2, 0.15, 0.0))
    finish = key(pelvis=(0, 0.68, 0.16), pelvis_yaw=24, chest_yaw=22, chest_lean=30, head_pitch=-10,
                 front_foot=(0.12, 0, 0.3), back_foot=(-0.1, 0.1, 0.02), front_yaw=-10, back_yaw=-30, back_heel=-50,
                 hand_l=(0.3, 0.7, 0.0), hand_r=(0.12, 0.62, 0.32),
                 elbow_l=(0.3, -0.1, -0.2), elbow_r=(-0.1, 0.1, 0.1))
    start = ready(0)
    if t < 0.2:
        return mix(start, cock, smooth(t / 0.2))
    if t < release:
        return mix(cock, fire, ((t - 0.2) / (release - 0.2)) ** 1.6)
    return mix(fire, finish, smooth((t - release) / (length - release)))


def lead(t, length=1.6):
    b = 0.01 * math.sin(2 * math.pi * t / length)
    return key(pelvis=(0, 0.66 + b, 0), pelvis_lean=20, chest_lean=10, head_yaw=-50, head_pitch=-8,
               front_foot=(0.26, 0, 0.0), back_foot=(-0.26, 0, 0.0), knee_l=(0.15, 0, 0.1), knee_r=(-0.15, 0, 0.1),
               hand_l=(0.2, 0.62, 0.22), hand_r=(-0.2, 0.62, 0.22),
               elbow_l=(0.3, -0.05, 0.0), elbow_r=(-0.3, -0.05, 0.0))


# --- Catcher and umpire -------------------------------------------------------------------------------------------

def crouch(t, length=2.0):
    b = 0.006 * math.sin(2 * math.pi * t / length)
    return key(pelvis=(0, 0.42 + b, -0.06), pelvis_lean=26, chest_lean=6, head_pitch=-6,
               front_foot=(0.26, 0, 0.06), back_foot=(-0.26, 0, 0.06), front_yaw=-25, back_yaw=25,
               front_heel=-20, back_heel=-20, knee_l=(0.4, 0.1, 0.3), knee_r=(-0.4, 0.1, 0.3),
               hand_l=(0.12, 0.72 + b, 0.36), hand_r=(-0.2, 0.5, 0.2),
               elbow_l=(0.3, -0.1, 0.0), elbow_r=(-0.3, -0.1, -0.1))


def catcher_catch(t, length=0.5, catch=0.22):
    start = crouch(0)
    got = key(pelvis=(0, 0.44, -0.04), pelvis_lean=22, chest_lean=4, head_pitch=4,
              front_foot=(0.26, 0, 0.06), back_foot=(-0.26, 0, 0.06), front_yaw=-25, back_yaw=25,
              front_heel=-20, back_heel=-20, knee_l=(0.4, 0.1, 0.3), knee_r=(-0.4, 0.1, 0.3),
              hand_l=(0.08, 0.86, 0.42), hand_r=(-0.12, 0.6, 0.26),
              elbow_l=(0.3, -0.1, 0.0), elbow_r=(-0.3, -0.1, -0.1))
    if t < catch:
        return mix(start, got, smooth(t / catch))
    return mix(got, start, smooth((t - catch) / (length - catch)) * 0.6)


def umpire(t, length=2.0):
    b = 0.006 * math.sin(2 * math.pi * t / length)
    return key(pelvis=(0, 0.6 + b, -0.06), pelvis_lean=30, chest_lean=12, head_pitch=-16,
               front_foot=(0.24, 0, 0.0), back_foot=(-0.24, 0, 0.0), front_yaw=-12, back_yaw=12,
               knee_l=(0.2, 0, 0.1), knee_r=(-0.2, 0, 0.1),
               hand_l=(0.2, 0.5, 0.2), hand_r=(-0.2, 0.5, 0.2),
               elbow_l=(0.3, 0.0, -0.1), elbow_r=(-0.3, 0.0, -0.1))


# --- Batting and pitching from the capture ------------------------------------------------------------------------

STANCE_RAISE = (0.55, 0.98)
# Stance of the approved concept (stored frame, X negated): hands lifted toward the back shoulder and the bat cocked
# up and back over the helmet toward the catcher.
STANCE_BAT = (-0.42, 0.88, -0.2)
STANCE_GRIP_LIFT = (0.03, 0.13, 0.0)
RECOVER = (1.62, 2.4)


def swing_game(t):
    """The captured swing on the game's swing clock (load 0.74, plant 1.0, launch 1.075, contact 1.165).

    Before the launch the hands are lifted and the bat is cocked up and back toward the stance of the approved concept
    (the capture holds it flat, 20-25 degrees); the top hand moves onto the handle with it. From 0.98 on it is the capture as recorded,
    up to the finish (bat over the shoulder). After RECOVER[0] the capture's batter lets go with one hand and walks
    off; the game instead goes back to the stance with the bat in both hands by RECOVER[1] (the clip ends at 2.5).
    """
    if t > RECOVER[0]:
        # The finish drifts on slowly (no frozen pose) while it blends into the stance.
        finish = keys(SWING).sample(RECOVER[0] + (t - RECOVER[0]) * 0.15)
        weight = min(1.0, (t - RECOVER[0]) / (RECOVER[1] - RECOVER[0]))
        return sdrig.blend(finish, swing_game(0.23), weight)
    p = keys(SWING).sample(t)
    weight = 1.0 - smooth((t - STANCE_RAISE[0]) / (STANCE_RAISE[1] - STANCE_RAISE[0]))
    if weight <= 0.0:
        return p
    d = np.array(p["bat"], float)
    d /= np.linalg.norm(d)
    target = np.array(STANCE_BAT, float)
    raised = d * (1.0 - 0.55 * weight) + target / np.linalg.norm(target) * 0.95 * weight
    raised /= np.linalg.norm(raised)
    p["bat"] = list(raised)
    p["grip"] = list(np.array(p["grip"], float) + np.array(STANCE_GRIP_LIFT) * weight)
    direction = sdrig.w(raised)
    direction /= np.linalg.norm(direction)
    knob = sdrig.w(p["grip"]) - direction * sdrig.LEAD_HAND
    top = knob + direction * sdrig.TOP_HAND
    hand = sdrig.w(p["hand_r"])
    hand = hand + (top - hand) * weight
    p["hand_r"] = [-hand[0], hand[1], hand[2]]
    return p


def stance(t, length=1.6):
    return swing_game(0.23 + 0.13 * math.sin(2 * math.pi * t / length))


def broadcast_swing(t):
    """rig_clips back/swing: stride 0.3, contact 0.42, length 1.0 -> the swing clock."""
    knots = [(0.0, 0.46), (0.3, 1.0), (0.42, 1.165), (1.0, 1.745)]
    for (a, ga), (b, gb) in zip(knots, knots[1:]):
        if t <= b:
            return swing_game(ga + (gb - ga) * (t - a) / (b - a))
    return swing_game(1.745)


def slump(t, length=0.8):
    start = dict(stance(0))
    end = key(pelvis=(0.0, 0.77, 0.0), pelvis_yaw=70, chest_yaw=-10, chest_lean=12, head_pitch=-24, head_yaw=60,
              front_foot=(0.04, 0, 0.17), back_foot=(-0.02, 0, -0.19), front_yaw=70, back_yaw=80,
              hand_l=(-0.05, 0.72, 0.3), hand_r=(-0.12, 0.76, 0.2), elbow_l=(0.2, -0.1, -0.2),
              elbow_r=(-0.2, -0.1, -0.2))
    s = smooth(t / length)
    pose = mix({k: v for k, v in start.items() if k not in ("grip", "bat")}, end, s)
    return pose


def pitch_game(t):
    return keys(PITCH).sample(t)


def broadcast_pitch(t, length=1.95, release=1.0):
    """rig_clips front/pitch (release at 1.0): the captured delivery at real speed into the release."""
    m = keys(PITCH).events["release"] + (t - release)
    pose = pitch_game(m)
    if t < 0.25:
        pose = mix(pitcher_set(0), pose, smooth(t / 0.25))
    return pose


CLIPS = {
    # name: (pose function of t, length, loop, view, look role)
    "front/idle": (idle, 2.0, True),
    "front/set": (pitcher_set, 2.0, True),
    "front/pitch": (broadcast_pitch, 1.95, False),
    "front/ready": (ready, 1.2, True),
    "front/catch": (catch_fly, 0.6, False),
    "front/throw": (throw, 0.7, False),
    "front/run": (run, 0.42, True),
    "back/stance": (stance, 1.6, True),
    "back/swing": (broadcast_swing, 1.0, False),
    "back/slump": (slump, 0.8, False),
    "back/crouch": (crouch, 2.0, True),
    "back/catch": (catcher_catch, 0.5, False),
    "back/umpire": (umpire, 2.0, True),
    "side/run": (lambda t: run(t, 0.44, 18.0), 0.44, True),
    "side/lead": (lead, 1.6, True),
}
