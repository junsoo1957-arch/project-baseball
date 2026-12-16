"""PB-VISUAL-002 team-colour and skin tint of prerendered frames (the same maths as
scripts/ui/characters/v2/v2_tint.gdshader), for previews and comparison sheets.

Team-coloured surfaces render in a neutral grey (character.KIT_GREY); the mask render marks them in R, skin in G,
hair in B. A kit pixel takes the team colour scaled by its brightness against KIT_REF; brighter than that (a
highlight) it lifts toward white. Skin and hair are scaled per channel by new / base colour.
"""
import numpy as np

KIT_REF = 0.56


def hex_rgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], float) / 255.0


def tint(rgba, mask, team="#1d2c52", skin=None, base_skin="#fcc0a0", hair=None, base_hair="#2a2128"):
    """rgba: HxWx4 uint8, mask: HxWx3 (or 4) uint8 at the same size. Returns uint8 RGBA."""
    col = rgba[..., :3].astype(float) / 255.0
    m = mask[..., :3].astype(float) / 255.0
    team = hex_rgb(team)
    lum = col @ np.array([0.299, 0.587, 0.114])
    shade = lum / KIT_REF
    lifted = np.where(shade[..., None] <= 1.0, team[None, None] * shade[..., None],
                      team + (1.0 - team) * np.clip((shade[..., None] - 1.0) / (1.0 / KIT_REF - 1.0), 0, 1))
    out = col * (1 - m[..., :1]) + lifted * m[..., :1]
    if skin:
        ratio = hex_rgb(skin) / np.maximum(hex_rgb(base_skin), 1e-3)
        out = out * (1 - m[..., 1:2]) + np.clip(out * ratio, 0, 1) * m[..., 1:2]
    if hair:
        ratio = hex_rgb(hair) / np.maximum(hex_rgb(base_hair), 1e-3)
        out = out * (1 - m[..., 2:3]) + np.clip(out * ratio, 0, 1) * m[..., 2:3]
    res = rgba.copy()
    res[..., :3] = np.clip(out * 255 + 0.5, 0, 255).astype(np.uint8)
    return res
