"""Pack the generated candidate art into the existing C pose anchors (Pillow, NumPy)."""

import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
STAGE = HERE.parent
POSES = json.loads((STAGE / "art/meta.json").read_text())
SOURCE = Image.open(HERE / "source.png").convert("RGBA")
SAMPLING = Image.Resampling.BICUBIC
SOURCE_PIXELS = np.array(SOURCE)
GENERIC = STAGE.parents[1] / "assets/characters/mesh/batter/skins/generic"


def region(box):
    image = SOURCE.crop(box)
    pixels = np.array(image)
    # Discard the generator's transparent backdrop glow while keeping antialiased outlines.
    alpha = np.clip((pixels[:, :, 3].astype(float) - 78) * (255 / 158), 0, 255)
    pixels[:, :, 3] = alpha.astype(np.uint8)
    pixels[alpha == 0] = 0
    return Image.fromarray(pixels)


def save_part(image, filename):
    image.save(HERE / (filename + ".png"))
    rgba = np.array(image).astype(float)
    red, green, blue, alpha = (rgba[:, :, i] for i in range(4))
    mask = np.zeros_like(rgba, dtype=np.uint8)
    mask[:, :, 0] = (np.clip((blue - red - 6) / 30, 0, 1) * (alpha > 20) * 220).astype(np.uint8)
    mask[:, :, 1] = ((red > green + 17) & (green > blue + 22) & (red > 145) & (alpha > 20)) * 210
    mask[:, :, 3] = 255
    Image.fromarray(mask).save(HERE / (filename + "_mask.png"))


def fabric_arm(name, landmarks):
    # C already has the pose-specific silhouette. Transfer the painted fabric shading along
    # its shoulder/elbow/cuff path and keep the exact original alpha and outline.
    original = np.array(Image.open(STAGE / "art" / (name + ".png")).convert("RGBA"))
    h, w = original.shape[:2]
    grid = np.stack(np.meshgrid(np.arange(w), np.arange(h)), axis=-1)
    length_at = np.full((h, w), 0.0)
    cross_at = np.full((h, w), 0.0)
    distance = np.full((h, w), np.inf)
    points = np.array([landmarks[key] for key in ("shoulder_px", "elbow_px", "wrist_px")])
    for index, (start, end) in enumerate(zip(points, points[1:])):
        span = end - start
        length = np.linalg.norm(span)
        along = span / length
        ray = grid - start
        phase = np.clip(ray @ along / length, 0, 1)
        lateral = ray @ np.array([-along[1], along[0]])
        squared = np.sum((ray - phase[:, :, None] * span) ** 2, axis=-1)
        closer = squared < distance
        cross_at[closer] = lateral[closer]
        length_at[closer] = (phase[closer] + index) * 0.5
        distance[closer] = squared[closer]
    rgb = original[:, :, :3]
    white = (rgb[:, :, 0] > 145) & (rgb[:, :, 1] > 145)
    navy = (rgb[:, :, 2].astype(int) - rgb[:, :, 0] > 45)
    stripe = navy & (length_at >= .298) & (length_at <= .343)
    # Separate the sleeve and undersleeve bands from the painted extension module.
    sample_x = np.where(white, 567 + length_at * 275, 722 + (length_at - .3) * 345)
    sample_y = 767 + np.clip(cross_at / 40, -1, 1) * 38
    samples = SOURCE_PIXELS[sample_y.astype(int), np.clip(sample_x, 556, 972).astype(int)]
    fabric = (samples[:, :, 3] > 180) & (white | navy)
    rgb[fabric] = samples[:, :, :3][fabric]
    rgb[stripe] = [218, 168, 72]
    save_part(Image.fromarray(original), name)


def painted_grip(key, landmarks):
    # The texture uses the C grip's original anchors; the bat is still one separate prop.
    original = Image.open(STAGE / "art" / f"batter_{key}_grip.png")
    dest = Image.new("RGBA", (original.width * 2, original.height * 2))
    glove = region((1111, 630, 1450, 893))
    mid = np.array(landmarks["mid_px"]) * 2
    half_gap = float(landmarks["h_units"]) * 2.256 * 2
    for side, direction in (("l", 1), ("r", -1)):
        fist = mid + [0, direction * half_gap]
        cuff = np.array(landmarks[f"cuff_{side}_px"]) * 2
        # Artwork points: center of cuff and palm. Map both to the C anchors so
        # the shoulder fit uses the same cuff and each palm stays on the handle.
        source_cuff, source_palm = np.array([27, 151]), np.array([222, 142])
        axis = (fist - cuff) / np.linalg.norm(fist - cuff)
        original_axis = (source_palm - source_cuff) / np.linalg.norm(source_palm - source_cuff)
        basis = np.column_stack((axis, [-axis[1], axis[0]]))
        old_basis = np.column_stack((original_axis, [-original_axis[1], original_axis[0]]))
        scale = np.diag([np.linalg.norm(fist - cuff) / np.linalg.norm(source_palm - source_cuff), .50])
        inverse = np.linalg.inv(basis @ scale @ old_basis.T)
        offset = source_cuff - inverse @ cuff
        coeffs = np.column_stack((inverse, offset)).ravel()
        dest.alpha_composite(glove.transform(dest.size, Image.Transform.AFFINE, coeffs, SAMPLING))
    save_part(dest.resize(original.size, Image.Resampling.LANCZOS), f"batter_{key}_grip")


def painted_jersey():
    # Trace the trunk under the atlas's hanging sleeves. The C arms draw the
    # sleeves themselves, so the jersey must end at their shoulder seams.
    torso = region((580, 80, 957, 469))
    seam = Image.new("L", (torso.width * 2, torso.height * 2))
    edge = [(165, 0), (270, 0), (270, 60), (244, 84), (208, 125),
            (198, 175), (213, 222), (248, 256), (297, 254), (323, 389),
            (45, 389), (83, 269), (73, 234), (56, 199), (50, 151), (73, 105)]
    ImageDraw.Draw(seam).polygon([(x * 2, y * 2) for x, y in edge], fill=255)
    seam = np.array(seam.resize(torso.size, Image.Resampling.LANCZOS), dtype=float)
    pixels = np.array(torso)
    pixels[:, :, 3] = (pixels[:, :, 3] * seam / 255).astype(np.uint8)
    # Keep a rear belt loop where the generated body shows a face-on buckle.
    pixels[302:353, 130:210, :3] = pixels[302:353, 110:130, :3].repeat(4, axis=1)
    save_part(Image.fromarray(pixels), "jersey")


def painted_lower_body():
    boot = region((1060, 140, 1482, 413))
    boot_rect = {"leg_l": (5, 331, 120, 80), "leg_r": (88, 331, 151, 84)}
    for name in ("seat", "leg_l", "leg_r"):
        tex = Image.open(GENERIC / (name + ".png")).convert("RGBA")
        pixels = np.array(tex)
        body = pixels[:, :, 0] >= 150
        for y, row in enumerate(body):
            locations = np.flatnonzero(row)
            if locations.size == 0:
                continue
            u = np.linspace(0, 1, locations.size)
            crease = np.cos((u * 1.8 + y / 164) * np.pi) * 8
            light = np.sin(u * np.pi) * 28 + crease
            pixels[y, locations, :3] = np.clip([203, 201, 216] + light[:, None], 0, 255)
        if name in boot_rect:
            x, y, width, height = boot_rect[name]
            pixels[y + 4:, :, 3] = 0
            pixels[:y, :, :3][(pixels[:y, :, 2] > 70) & (pixels[:y, :, 0] < 50)] = [34, 42, 78]
            tex = Image.fromarray(pixels)
            tex.alpha_composite(boot.resize((width, height), Image.Resampling.LANCZOS), (x, y))
        else:
            tex = Image.fromarray(pixels)
        save_part(tex, name)


def main():
    save_part(region((58, 63, 508, 465)), "helmet_head")
    painted_jersey()
    painted_lower_body()
    for key, pose in POSES.items():
        for side in ("l", "r"):
            fabric_arm(f"batter_{key}_arm_{side}", pose[f"arm_{side}"])
        painted_grip(key, pose["grip"])


if __name__ == "__main__":
    main()
