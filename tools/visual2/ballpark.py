"""PB-VISUAL-002 outdoor dusk ballpark, built in Blender (bpy) from tools/visual2/visual2.json.

The same scene lights the characters (tools/visual2/render_frames.py), so players and park share one light.
Metres: home plate centre at the origin, +y toward centre field, +x toward first base, z up.
"""
import json
import math
import os
import random

import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
FONT = os.path.join(HERE, "..", "..", "assets", "fonts", "diamond_sans_korean.otf")


def srgb(hex_colour, alpha=1.0):
    h = hex_colour.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    lin = [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c]
    return (lin[0], lin[1], lin[2], alpha)


# --- Scene helpers ------------------------------------------------------------------------------------------------

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    return scene


def link(obj, collection=None):
    (collection or bpy.context.scene.collection).objects.link(obj)
    return obj


def collection(name):
    col = bpy.data.collections.get(name) or bpy.data.collections.new(name)
    if col.name not in bpy.context.scene.collection.children:
        bpy.context.scene.collection.children.link(col)
    return col


def mesh_object(name, verts, faces, col=None, uvs=None, smooth=False, colours=None):
    mesh = bpy.data.meshes.new(name)
    verts = np.asarray(verts, dtype=np.float32).reshape(-1, 3)
    faces = [list(f) for f in faces]
    mesh.from_pydata(verts.tolist(), [], faces)
    if uvs is not None:
        layer = mesh.uv_layers.new(name="UVMap")
        uv = np.asarray(uvs, dtype=np.float32).reshape(-1, 2)
        loop_uv = uv[[li.vertex_index for li in mesh.loops]]
        layer.data.foreach_set("uv", loop_uv.ravel())
    if colours is not None:
        attr = mesh.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        attr.data.foreach_set("color", np.asarray(colours, dtype=np.float32).ravel())
    mesh.update()
    if smooth:
        mesh.shade_smooth()
    return link(bpy.data.objects.new(name, mesh), col)


def fast_mesh(name, verts, tris, col=None, colours=None):
    """Large triangle meshes (crowd) without Python lists."""
    mesh = bpy.data.meshes.new(name)
    verts = np.asarray(verts, dtype=np.float32).reshape(-1, 3)
    tris = np.asarray(tris, dtype=np.int32).reshape(-1, 3)
    mesh.vertices.add(len(verts))
    mesh.vertices.foreach_set("co", verts.ravel())
    mesh.loops.add(tris.size)
    mesh.loops.foreach_set("vertex_index", tris.ravel())
    mesh.polygons.add(len(tris))
    mesh.polygons.foreach_set("loop_start", np.arange(0, tris.size, 3, dtype=np.int32))
    mesh.polygons.foreach_set("loop_total", np.full(len(tris), 3, dtype=np.int32))
    mesh.update(calc_edges=True)
    mesh.validate()
    if colours is not None:
        attr = mesh.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        attr.data.foreach_set("color", np.asarray(colours, dtype=np.float32).ravel())
    return link(bpy.data.objects.new(name, mesh), col)


def assign(obj, mat):
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    return obj


# --- Materials ----------------------------------------------------------------------------------------------------

class Shading:
    """Material factory; every material fades into the dusk haze with camera distance."""

    def __init__(self, cfg):
        self.cfg = cfg
        self.haze = self._haze_group()

    def _haze_group(self):
        r = self.cfg["render"]
        group = bpy.data.node_groups.new("Haze", "ShaderNodeTree")
        group.interface.new_socket("Shader", in_out="INPUT", socket_type="NodeSocketShader")
        group.interface.new_socket("Shader", in_out="OUTPUT", socket_type="NodeSocketShader")
        n, l = group.nodes, group.links
        gin, gout = n.new("NodeGroupInput"), n.new("NodeGroupOutput")
        cam = n.new("ShaderNodeCameraData")
        ramp = n.new("ShaderNodeMapRange")
        ramp.interpolation_type = "SMOOTHSTEP"
        ramp.inputs["From Min"].default_value = r["haze_start"]
        ramp.inputs["From Max"].default_value = r["haze_end"]
        ramp.inputs["To Max"].default_value = r["haze_strength"]
        l.new(cam.outputs["View Distance"], ramp.inputs["Value"])
        emit = n.new("ShaderNodeEmission")
        emit.inputs["Color"].default_value = srgb(r["haze"])
        emit.inputs["Strength"].default_value = 1.0
        # Only camera rays see the haze, so it never lights the scene.
        path = n.new("ShaderNodeLightPath")
        gate = n.new("ShaderNodeMath")
        gate.operation = "MULTIPLY"
        l.new(ramp.outputs["Result"], gate.inputs[0])
        l.new(path.outputs["Is Camera Ray"], gate.inputs[1])
        mix = n.new("ShaderNodeMixShader")
        l.new(gate.outputs[0], mix.inputs["Fac"])
        l.new(gin.outputs[0], mix.inputs[1])
        l.new(emit.outputs[0], mix.inputs[2])
        l.new(mix.outputs[0], gout.inputs[0])
        return group

    def finish(self, mat, shader_socket):
        nodes, links = mat.node_tree.nodes, mat.node_tree.links
        out = nodes.get("Material Output") or nodes.new("ShaderNodeOutputMaterial")
        haze = nodes.new("ShaderNodeGroup")
        haze.node_tree = self.haze
        links.new(shader_socket, haze.inputs[0])
        links.new(haze.outputs[0], out.inputs["Surface"])
        return mat

    def new(self, name):
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        nodes = mat.node_tree.nodes
        for node in list(nodes):
            if node.type != "OUTPUT_MATERIAL":
                nodes.remove(node)
        return mat

    def plain(self, name, colour, roughness=0.7, metallic=0.0, emission=None, strength=0.0, sheen=0.0, coat=0.0):
        mat = self.new(name)
        bsdf = mat.node_tree.nodes.new("ShaderNodeBsdfPrincipled")
        bsdf.inputs["Base Color"].default_value = srgb(colour) if isinstance(colour, str) else colour
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Sheen Weight"].default_value = sheen
        bsdf.inputs["Coat Weight"].default_value = coat
        if emission:
            bsdf.inputs["Emission Color"].default_value = srgb(emission)
            bsdf.inputs["Emission Strength"].default_value = strength
        return self.finish(mat, bsdf.outputs[0])

    def vertex_colour(self, name, roughness=0.75):
        mat = self.new(name)
        nodes, links = mat.node_tree.nodes, mat.node_tree.links
        attr = nodes.new("ShaderNodeAttribute")
        attr.attribute_name = "Col"
        bsdf = nodes.new("ShaderNodeBsdfPrincipled")
        bsdf.inputs["Roughness"].default_value = roughness
        links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
        return self.finish(mat, bsdf.outputs[0])

    def image(self, name, path, roughness=0.6, emission=0.0, repeat=False, alpha=False):
        mat = self.new(name)
        nodes, links = mat.node_tree.nodes, mat.node_tree.links
        tex = nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(path, check_existing=True)
        tex.extension = "REPEAT" if repeat else "EXTEND"
        bsdf = nodes.new("ShaderNodeBsdfPrincipled")
        bsdf.inputs["Roughness"].default_value = roughness
        links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        if emission > 0:
            links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
            bsdf.inputs["Emission Strength"].default_value = emission
        if alpha:
            links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
        return self.finish(mat, bsdf.outputs[0])


def _math(nodes, links, op, a, b=None, value=None):
    node = nodes.new("ShaderNodeMath")
    node.operation = op
    for i, src in enumerate((a, b)):
        if src is None:
            continue
        if isinstance(src, (int, float)):
            node.inputs[i].default_value = src
        else:
            links.new(src, node.inputs[i])
    if value is not None:
        node.inputs[1].default_value = value
    return node.outputs[0]


def _mix(nodes, links, fac, a, b):
    node = nodes.new("ShaderNodeMix")
    node.data_type = "RGBA"
    links.new(fac, node.inputs["Factor"])
    for socket, src in ((node.inputs[6], a), (node.inputs[7], b)):
        if isinstance(src, tuple):
            socket.default_value = src
        else:
            links.new(src, socket)
    return node.outputs[2]


def ground_material(shading, textures, bounds):
    """Grass with mowing stripes, clay, warning track and chalk from the two painted layout masks."""
    mat = shading.new("Ground")
    n, l = mat.node_tree.nodes, mat.node_tree.links
    coord = n.new("ShaderNodeTexCoord")
    xyz = n.new("ShaderNodeSeparateXYZ")
    l.new(coord.outputs["Object"], xyz.inputs[0])

    def sample(path, box):
        x0, x1, y0, y1 = box
        u = _math(n, l, "MULTIPLY", _math(n, l, "SUBTRACT", xyz.outputs["X"], x0), 1.0 / (x1 - x0))
        v = _math(n, l, "MULTIPLY", _math(n, l, "SUBTRACT", xyz.outputs["Y"], y0), 1.0 / (y1 - y0))
        uv = n.new("ShaderNodeCombineXYZ")
        l.new(u, uv.inputs["X"])
        l.new(v, uv.inputs["Y"])
        tex = n.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(path, check_existing=True)
        tex.image.colorspace_settings.name = "Non-Color"
        tex.extension = "EXTEND"
        tex.interpolation = "Cubic"
        l.new(uv.outputs[0], tex.inputs["Vector"])
        inside_x = _math(n, l, "MULTIPLY", _math(n, l, "GREATER_THAN", u, 0.0), _math(n, l, "LESS_THAN", u, 1.0))
        inside_y = _math(n, l, "MULTIPLY", _math(n, l, "GREATER_THAN", v, 0.0), _math(n, l, "LESS_THAN", v, 1.0))
        return tex.outputs["Color"], _math(n, l, "MULTIPLY", inside_x, inside_y)

    far, _ = sample(textures["far"], bounds["far"])
    near, in_near = sample(textures["near"], bounds["near"])
    masks = _mix(n, l, in_near, far, near)
    sep = n.new("ShaderNodeSeparateColor")
    l.new(masks, sep.inputs[0])
    clay_m, chalk_m, track_m = sep.outputs[0], sep.outputs[1], sep.outputs[2]

    # Grass: bands across the field from home plate, a checker in the infield, fine noise and clumps.
    band = _math(n, l, "MODULO", _math(n, l, "DIVIDE", xyz.outputs["Y"], 6.0), 2.0)
    band = _math(n, l, "GREATER_THAN", band, 1.0)
    across = _math(n, l, "GREATER_THAN", _math(n, l, "MODULO", _math(n, l, "DIVIDE", _math(n, l, "ADD", xyz.outputs["X"], 300.0), 6.0), 2.0), 1.0)
    near_infield = _math(n, l, "LESS_THAN", _math(n, l, "ADD", _math(n, l, "ABSOLUTE", xyz.outputs["X"]), xyz.outputs["Y"]), 55.0)
    checker = _math(n, l, "ABSOLUTE", _math(n, l, "SUBTRACT", band, _math(n, l, "MULTIPLY", _math(n, l, "MULTIPLY", across, near_infield), 0.0)))
    noise = n.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 0.35
    noise.inputs["Detail"].default_value = 6.0
    l.new(coord.outputs["Object"], noise.inputs["Vector"])
    # PB-VISUAL-002-R2: broad patches (wear, watering) and blade speckle so the turf is not a flat colour.
    patches = n.new("ShaderNodeTexNoise")
    patches.inputs["Scale"].default_value = 0.06
    patches.inputs["Detail"].default_value = 4.0
    l.new(coord.outputs["Object"], patches.inputs["Vector"])
    fine = n.new("ShaderNodeTexNoise")
    fine.inputs["Scale"].default_value = 60.0
    fine.inputs["Detail"].default_value = 8.0
    l.new(coord.outputs["Object"], fine.inputs["Vector"])
    blades = n.new("ShaderNodeTexVoronoi")
    blades.inputs["Scale"].default_value = 420.0
    l.new(coord.outputs["Object"], blades.inputs["Vector"])
    light_grass = _mix(n, l, noise.outputs["Fac"], srgb("#3f962c"), srgb("#4ba233"))
    dark_grass = _mix(n, l, noise.outputs["Fac"], srgb("#225c1a"), srgb("#2a681f"))
    grass = _mix(n, l, checker, dark_grass, light_grass)
    grass = _mix(n, l, _math(n, l, "MULTIPLY", patches.outputs["Fac"], 0.45), grass, srgb("#5c8f32"))
    grass = _mix(n, l, _math(n, l, "MULTIPLY", fine.outputs["Fac"], 0.35), grass, srgb("#28601f"))
    grass = _mix(n, l, _math(n, l, "MULTIPLY", blades.outputs["Distance"], 0.5), grass, srgb("#1f5419"))

    clay_noise = n.new("ShaderNodeTexNoise")
    clay_noise.inputs["Scale"].default_value = 3.0
    clay_noise.inputs["Detail"].default_value = 10.0
    l.new(coord.outputs["Object"], clay_noise.inputs["Vector"])
    clods = n.new("ShaderNodeTexNoise")
    clods.inputs["Scale"].default_value = 38.0
    clods.inputs["Detail"].default_value = 6.0
    clods.inputs["Roughness"].default_value = 0.7
    l.new(coord.outputs["Object"], clods.inputs["Vector"])
    grain = n.new("ShaderNodeTexVoronoi")
    grain.inputs["Scale"].default_value = 180.0
    l.new(coord.outputs["Object"], grain.inputs["Vector"])
    clay = _mix(n, l, clay_noise.outputs["Fac"], srgb("#7c4a31"), srgb("#9a5e3e"))
    clay = _mix(n, l, _math(n, l, "MULTIPLY", patches.outputs["Fac"], 0.5), clay, srgb("#6a3d29"))
    clay = _mix(n, l, _math(n, l, "MULTIPLY", clods.outputs["Fac"], 0.45), clay, srgb("#a8704c"))
    clay = _mix(n, l, _math(n, l, "MULTIPLY", grain.outputs["Distance"], 0.6), clay, srgb("#5e3524"))
    track = _mix(n, l, clay_noise.outputs["Fac"], srgb("#6e3f2b"), srgb("#7b4831"))

    colour = _mix(n, l, track_m, grass, track)
    colour = _mix(n, l, clay_m, colour, clay)
    colour = _mix(n, l, chalk_m, colour, srgb("#f1f0ea"))

    bsdf = n.new("ShaderNodeBsdfPrincipled")
    l.new(colour, bsdf.inputs["Base Color"])
    rough = _math(n, l, "ADD", _math(n, l, "MULTIPLY", clay_m, 0.1), 0.82)
    l.new(rough, bsdf.inputs["Roughness"])
    bsdf.inputs["Sheen Weight"].default_value = 0.35
    # A little sheen on the turf (grazing light on the blades); too much washes it out at the batter's eye level.
    l.new(_math(n, l, "MULTIPLY", _math(n, l, "SUBTRACT", 1.0, _math(n, l, "ADD", clay_m, track_m)), 0.3),
          bsdf.inputs["Sheen Weight"])
    bsdf.inputs["Sheen Tint"].default_value = srgb("#7fbf5a")
    bump = n.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.35
    bump.inputs["Distance"].default_value = 0.01
    dirt = _math(n, l, "ADD", clay_m, track_m)
    height = _mix(n, l, dirt, fine.outputs["Fac"], clods.outputs["Fac"])
    l.new(height, bump.inputs["Height"])
    l.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return shading.finish(mat, bsdf.outputs[0])


# --- Field geometry -----------------------------------------------------------------------------------------------

def boundary_radius(theta, field):
    """Playing-field wall distance from home at an angle (radians) from the centre-field axis."""
    t = abs(theta)
    if t <= math.pi / 4:
        fair = field["fence_line"] + (field["fence_centre"] - field["fence_line"]) * math.cos(2 * t)
    else:
        fair = field["fence_line"]
    side = 14.0
    phi = t - math.pi / 4
    beyond = side / math.sin(phi) if phi > 1e-4 else 1e9
    back = -field["backstop_y"] / -math.cos(t) if math.cos(t) < -1e-4 else 1e9
    return min(fair, beyond, back)


def boundary_point(theta, field):
    r = boundary_radius(theta, field)
    return Vector((math.sin(theta) * r, math.cos(theta) * r, 0.0))


def ground(shading, textures, bounds, col):
    x0, x1, y0, y1 = (-420.0, 420.0, -300.0, 520.0)
    obj = mesh_object("Ground", [(x0, y0, 0), (x1, y0, 0), (x1, y1, 0), (x0, y1, 0)], [(0, 1, 2, 3)], col)
    assign(obj, ground_material(shading, textures, bounds))
    return obj


def mound(field, mat, col):
    rings, segs = 14, 64
    cy = field["rubber_y"] - 0.46
    radius, height = field["mound_radius"] + 0.5, field["mound_height"]
    verts, faces = [(0.0, cy, height)], []
    for i in range(1, rings + 1):
        r = radius * i / rings
        z = height * (1.0 - (r / radius) ** 2) ** 1.4 if r < radius else 0.0
        z = max(z - 0.004, 0.0) if i == rings else z
        for j in range(segs):
            a = 2 * math.pi * j / segs
            verts.append((r * math.cos(a), cy + r * math.sin(a), z))
    for j in range(segs):
        faces.append((0, 1 + j, 1 + (j + 1) % segs))
    for i in range(rings - 1):
        for j in range(segs):
            a = 1 + i * segs + j
            b = 1 + i * segs + (j + 1) % segs
            faces.append((a, a + segs, b + segs, b))
    obj = mesh_object("Mound", verts, faces, col, smooth=True)
    return assign(obj, mat)


def box(name, centre, size, mat, col, rz=0.0, bevel=0.0):
    sx, sy, sz = (s / 2 for s in size)
    v = [(-sx, -sy, -sz), (sx, -sy, -sz), (sx, sy, -sz), (-sx, sy, -sz),
         (-sx, -sy, sz), (sx, -sy, sz), (sx, sy, sz), (-sx, sy, sz)]
    f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    obj = mesh_object(name, v, f, col)
    obj.location = centre
    obj.rotation_euler = (0, 0, rz)
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 3
    return assign(obj, mat)


def cylinder(name, base, radius, height, mat, col, sides=20):
    v, f = [], []
    for j in range(sides):
        a = 2 * math.pi * j / sides
        v.append((radius * math.cos(a), radius * math.sin(a), 0.0))
        v.append((radius * math.cos(a), radius * math.sin(a), height))
    for j in range(sides):
        a, b = 2 * j, 2 * ((j + 1) % sides)
        f.append((a, b, b + 1, a + 1))
    f.append(tuple(2 * j + 1 for j in range(sides)))
    obj = mesh_object(name, v, f, col, smooth=True)
    obj.location = base
    return assign(obj, mat)


def furniture(field, shading, col):
    white = shading.plain("Rubber", "#f4f4f0", roughness=0.55)
    # Home plate: a pentagon 17 in wide with its point toward the catcher.
    w, d = 0.216, 0.216
    plate = [(-w, d, 0), (w, d, 0), (w, 0.0, 0), (0, -d, 0), (-w, 0.0, 0)]
    top = [(x, y, 0.012) for x, y, _ in plate]
    faces = [(5, 6, 7, 8, 9)] + [(i, (i + 1) % 5, 5 + (i + 1) % 5, 5 + i) for i in range(5)]
    assign(mesh_object("HomePlate", plate + top, faces, col), white)
    rubber_top = field["mound_height"] + 0.02
    box("PitchersRubber", (0, field["rubber_y"], rubber_top - 0.02), (0.61, 0.152, 0.06), white, col)
    base = field["base_distance"] / math.sqrt(2.0)
    for name, (x, y) in (("FirstBase", (base - 0.19, base)), ("SecondBase", (0, 2 * base)), ("ThirdBase", (-base + 0.19, base))):
        box(name, (x, y, 0.045), (0.381, 0.381, 0.09), white, col, rz=math.pi / 4, bevel=0.03)


def ribbon(name, thetas, profile, field, mat, col, uv_scale=None, smooth=False):
    """A surface swept along the field boundary: profile is [(outward offset, height), ...]."""
    verts, uvs, faces = [], [], []
    pts = [boundary_point(t, field) for t in thetas]
    length = [0.0]
    for i in range(1, len(pts)):
        length.append(length[-1] + (pts[i] - pts[i - 1]).length)
    for i, t in enumerate(thetas):
        p = pts[i]
        a = pts[max(i - 1, 0)]
        b = pts[min(i + 1, len(pts) - 1)]
        tangent = (b - a).normalized()
        normal = Vector((tangent.y, -tangent.x, 0.0))
        if normal.dot(p) < 0:
            normal = -normal
        for j, (off, z) in enumerate(profile):
            q = p + normal * off
            verts.append((q.x, q.y, z))
            uvs.append((length[i] / (uv_scale or 1.0), j / max(len(profile) - 1, 1)))
    rows = len(profile)
    for i in range(len(thetas) - 1):
        for j in range(rows - 1):
            a = i * rows + j
            faces.append((a, a + rows, a + rows + 1, a + 1))
    obj = mesh_object(name, verts, faces, col, uvs=uvs, smooth=smooth)
    return assign(obj, mat)


def stand_profile(theta):
    """Outward offset and height rows of the seating bowl, lower in the outfield."""
    t = abs(math.degrees(theta))
    outfield = max(0.0, min(1.0, (52.0 - t) / 14.0))  # 1 in the outfield, 0 along the lines
    behind = max(0.0, min(1.0, (t - 150.0) / 15.0))  # 1 right behind home: the deck runs under the camera
    lower_depth = 26.0 - 8.0 * outfield + 24.0 * behind
    rise = 0.52 - 0.2 * outfield
    # No upper deck right behind home, where the broadcast camera sits.
    upper = (1.0 - outfield) * max(0.0, min(1.0, (168.0 - t) / 14.0))
    return lower_depth, rise, upper


def bowl(field, shading, col, thetas):
    concrete = shading.plain("Concrete", "#4c5160", roughness=0.85)
    seats = shading.plain("Seats", "#22305a", roughness=0.6)
    fascia = shading.plain("Fascia", "#162447", roughness=0.5)
    # One continuous lower bowl whose depth eases from the lines to the outfield bleachers.
    lower_rows = 18
    verts_lower = []
    for t in thetas:
        depth, rise, _ = stand_profile(t)
        verts_lower.append(depth)
    # Build lower deck rows directly so depth varies by angle.
    pts = [boundary_point(t, field) for t in thetas]
    verts, faces = [], []
    rows = lower_rows + 3
    for i, t in enumerate(thetas):
        depth, rise, _ = stand_profile(t)
        p = pts[i]
        a, b = pts[max(i - 1, 0)], pts[min(i + 1, len(pts) - 1)]
        tangent = (b - a).normalized()
        normal = Vector((tangent.y, -tangent.x, 0.0))
        if normal.dot(p) < 0:
            normal = -normal
        prof = [(0.0, field["fence_height"]), (1.2, field["fence_height"] + 0.3)]
        for k in range(lower_rows + 1):
            off = 1.2 + depth * k / lower_rows
            prof.append((off, field["fence_height"] + 0.3 + rise * (off - 1.2)))
        for off, z in prof:
            q = p + normal * off
            verts.append((q.x, q.y, z))
    for i in range(len(thetas) - 1):
        for j in range(rows - 1):
            a = i * rows + j
            faces.append((a, a + rows, a + rows + 1, a + 1))
    lower = assign(mesh_object("LowerDeck", verts, faces, col), seats)
    # Upper deck along the lines (and fading out toward the outfield).
    verts, faces, rows_u = [], [], 16
    for i, t in enumerate(thetas):
        depth, rise, upper = stand_profile(t)
        p = pts[i]
        a, b = pts[max(i - 1, 0)], pts[min(i + 1, len(pts) - 1)]
        tangent = (b - a).normalized()
        normal = Vector((tangent.y, -tangent.x, 0.0))
        if normal.dot(p) < 0:
            normal = -normal
        base_off = 1.2 + depth - 2.0
        base_z = field["fence_height"] + 0.3 + rise * depth + 4.0
        span = 22.0 * upper + 0.01
        for k in range(rows_u + 1):
            off = base_off + span * k / rows_u
            z = base_z + (0.62 * span * k / rows_u)
            q = p + normal * off
            verts.append((q.x, q.y, z * (0.35 + 0.65 * upper) if upper < 0.999 else z))
    for i in range(len(thetas) - 1):
        for j in range(rows_u):
            a = i * (rows_u + 1) + j
            faces.append((a, a + rows_u + 1, a + rows_u + 2, a + 1))
    upper_deck = assign(mesh_object("UpperDeck", verts, faces, col), seats)
    return lower, upper_deck, concrete, fascia


def crowd(field, shading, col, thetas, seed=7):
    """Seated people on both decks: a box body and a round head, coloured shirts. One mesh."""
    rng = random.Random(seed)
    shirts = ["#e6e4df", "#1d2e5c", "#2a3f7a", "#c9c7c2", "#9c2a30", "#d7b24a", "#3c6496", "#1a1a1c",
              "#b8602e", "#6f737c", "#f1efe9", "#24407a", "#8eaed8", "#4b2a5c", "#30343b", "#5d4a3a"]
    skins = ["#f1c9a5", "#e0ac83", "#c68a62", "#8d5a3b", "#f6d7bc"]
    caps = ["#1d2e5c", "#b8292f", "#151515", "#f2f2f2"]
    pts = [boundary_point(t, field) for t in thetas]
    verts, tris, cols = [], [], []

    body_v = np.array([[-.2, -.12, 0], [.2, -.12, 0], [.2, .12, 0], [-.2, .12, 0],
                       [-.18, -.1, .55], [.18, -.1, .55], [.18, .1, .55], [-.18, .1, .55]], np.float32)
    body_t = np.array([[0, 2, 1], [0, 3, 2], [4, 5, 6], [4, 6, 7], [0, 1, 5], [0, 5, 4], [1, 2, 6], [1, 6, 5],
                       [2, 3, 7], [2, 7, 6], [3, 0, 4], [3, 4, 7]], np.int32)
    head_v = np.array([[0, 0, -.11], [.11, 0, 0], [0, .11, 0], [-.11, 0, 0], [0, -.11, 0], [0, 0, .11]], np.float32)
    head_t = np.array([[0, 2, 1], [0, 3, 2], [0, 4, 3], [0, 1, 4], [5, 1, 2], [5, 2, 3], [5, 3, 4], [5, 4, 1]], np.int32)

    def add(part_v, part_t, origin, yaw, colour):
        c, s = math.cos(yaw), math.sin(yaw)
        rot = np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]], np.float32)
        start = sum(len(v) for v in verts)
        verts.append(part_v @ rot.T + np.asarray(origin, np.float32))
        tris.append(part_t + start)
        cols.append(np.tile(np.asarray(colour, np.float32), (len(part_v), 1)))

    for i in range(0, len(thetas) - 1):
        p, q = pts[i], pts[i + 1]
        seg = q - p
        seat_count = max(1, int(seg.length / 0.56))
        tangent = seg.normalized()
        normal = Vector((tangent.y, -tangent.x, 0.0))
        if normal.dot(p) < 0:
            normal = -normal
        yaw = math.atan2(-normal.y, -normal.x) + math.pi / 2  # facing the field
        depth, rise, upper = stand_profile(thetas[i])
        rows = []
        for k in range(1, 18):
            off = 1.2 + depth * k / 18
            rows.append((off, field["fence_height"] + 0.3 + rise * (off - 1.2)))
        if upper > 0.05:
            base_off = 1.2 + depth - 2.0
            base_z = field["fence_height"] + 0.3 + rise * depth + 4.0
            span = 22.0 * upper
            for k in range(1, 15):
                off = base_off + span * k / 15
                rows.append((off, base_z + 0.62 * span * k / 15))
        for off, z in rows:
            for s in range(seat_count):
                if rng.random() > 0.93:
                    continue
                pos = p + seg * ((s + rng.uniform(0.3, 0.7)) / seat_count) + normal * (off + rng.uniform(-0.1, 0.1))
                shirt = srgb(rng.choice(shirts))
                scale_h = rng.uniform(0.9, 1.08)
                add(body_v * np.array([1, 1, scale_h], np.float32), body_t, (pos.x, pos.y, z), yaw, shirt)
                head_col = srgb(rng.choice(caps)) if rng.random() < 0.3 else srgb(rng.choice(skins))
                add(head_v, head_t, (pos.x, pos.y, z + 0.55 * scale_h + 0.12), yaw, head_col)
    obj = fast_mesh("Crowd", np.concatenate(verts), np.concatenate(tris), col, np.concatenate(cols))
    return assign(obj, shading.vertex_colour("CrowdShirts"))


# --- Painted boards ------------------------------------------------------------------------------------------------

def paint_boards(out_dir):
    from PIL import Image, ImageDraw, ImageFilter, ImageFont
    os.makedirs(out_dir, exist_ok=True)
    big = ImageFont.truetype(FONT, 150)
    mid = ImageFont.truetype(FONT, 64)
    small = ImageFont.truetype(FONT, 44)
    # Centre-field video board.
    img = Image.new("RGB", (2048, 1024), "#0b1530")
    d = ImageDraw.Draw(img)
    for y in range(1024):
        t = y / 1023
        d.line([(0, y), (2048, y)], fill=(int(12 + 20 * t), int(24 + 30 * t), int(60 + 60 * t)))
    d.rounded_rectangle((60, 60, 1988, 964), 40, outline="#3d8bfd", width=10)
    d.text((1024, 330), "PROJECT", font=big, fill="#ffffff", anchor="mm")
    d.text((1024, 500), "BASEBALL", font=big, fill="#ffd977", anchor="mm")
    d.line((420, 610, 1628, 610), fill="#3d8bfd", width=8)
    teams = [("PB", "0 0 1 0 0 2 0", "3"), ("WS", "0 1 0 0 0 0 0", "1")]
    for k, (team, runs, total) in enumerate(teams):
        y = 700 + k * 110
        d.text((300, y), team, font=mid, fill="#ffffff", anchor="lm")
        d.text((560, y), runs.replace(" ", "    "), font=mid, fill="#cfe0ff", anchor="lm")
        d.text((1740, y), total, font=mid, fill="#ffd977", anchor="mm")
    img.save(os.path.join(out_dir, "board_main.png"))
    # Side boards: player of the day style panel.
    img = Image.new("RGB", (1024, 640), "#101c3d")
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((24, 24, 1000, 616), 26, outline="#7db7ff", width=8)
    d.text((512, 200), "PB", font=big, fill="#ffffff", anchor="mm")
    d.text((512, 400), "HOME RUN", font=mid, fill="#ffd977", anchor="mm")
    d.text((512, 500), "B ● ● ●  S ● ●  O ● ●", font=small, fill="#9fb4d9", anchor="mm")
    img.save(os.path.join(out_dir, "board_side.png"))
    # LED ribbon.
    img = Image.new("RGB", (4096, 128), "#0a1330")
    d = ImageDraw.Draw(img)
    x = 0
    while x < 4096:
        d.text((x + 20, 64), "PROJECT BASEBALL", font=ImageFont.truetype(FONT, 72), fill="#e8f0ff", anchor="lm")
        d.text((x + 760, 64), "●", font=ImageFont.truetype(FONT, 60), fill="#3d8bfd", anchor="lm")
        x += 860
    img.save(os.path.join(out_dir, "ribbon.png"))
    # Floodlight bank: a grid of round lamps.
    img = Image.new("RGB", (512, 256), "#20242c")
    d = ImageDraw.Draw(img)
    for r in range(4):
        for c in range(8):
            cx, cy = 32 + c * 64, 32 + r * 64
            d.ellipse((cx - 26, cy - 26, cx + 26, cy + 26), fill="#fffaf0")
    img.save(os.path.join(out_dir, "lamps.png"))


def scoreboard(field, shading, col, boards, k=0.7):
    """Centre-field video board with two side boards and pennants; k scales the whole group."""
    frame = shading.plain("BoardFrame", "#151d33", roughness=0.5)
    r = boundary_radius(0.0, field) + 34.0
    base_z = 9.0
    box("BoardBody", (0, r + 1.2, base_z + 6.6 * k), (32 * k, 2.0, 14.0 * k), frame, col)
    screen = shading.image("BoardScreen", os.path.join(boards, "board_main.png"), roughness=0.3, emission=2.4)
    w, h = 29.0 * k, 14.5 * 0.92 * k
    plane = mesh_object("BoardScreen", [(-w / 2, r, base_z + 0.4 * k), (w / 2, r, base_z + 0.4 * k),
                                         (w / 2, r, base_z + (0.4 + 14.5 * 0.92 * 0.97) * k),
                                         (-w / 2, r, base_z + (0.4 + 14.5 * 0.92 * 0.97) * k)],
                        [(0, 1, 2, 3)], col, uvs=[(0, 0), (1, 0), (1, 1), (0, 1)])
    assign(plane, screen)
    side = shading.image("SideBoard", os.path.join(boards, "board_side.png"), roughness=0.3, emission=2.0)
    for sx in (-1, 1):
        x = sx * 27.0 * k
        y = boundary_radius(math.atan2(x, r), field) + 30.0
        box("SideBoardBody%d" % sx, (x, y + 0.8, base_z + 4.2 * k), (12 * k, 1.4, 7.6 * k), frame, col, rz=-sx * 0.25)
        q = mesh_object("SideBoard%d" % sx, [(-5.6 * k, 0, -3.3 * k), (5.6 * k, 0, -3.3 * k), (5.6 * k, 0, 3.3 * k),
                                             (-5.6 * k, 0, 3.3 * k)], [(0, 1, 2, 3)], col,
                        uvs=[(0, 0), (1, 0), (1, 1), (0, 1)])
        q.location = (x, y, base_z + 4.2 * k)
        q.rotation_euler = (0, 0, -sx * 0.25)
        assign(q, side)
    # Pennants on top of the main board.
    flag = shading.plain("Flag", "#1d2e5c", roughness=0.6)
    pole = shading.plain("FlagPole", "#c9ccd4", roughness=0.3, metallic=0.8)
    for i in range(-2, 3):
        x = i * 6.0 * k
        cylinder("FlagPole%d" % i, (x, r + 1.2, base_z + 13.6 * k), 0.08, 5.0 * k, pole, col, sides=8)
        box("Flag%d" % i, (x + 1.0 * k, r + 1.2, base_z + 13.6 * k + 4.2 * k), (2.0 * k, 0.05, 1.2 * k), flag, col)


def light_towers(field, shading, col, boards, cfg):
    steel = shading.plain("TowerSteel", "#3a404c", roughness=0.45, metallic=0.6)
    lamp = shading.image("LampBank", os.path.join(boards, "lamps.png"), roughness=0.4, emission=28.0)
    lights = cfg["lights"]
    towers = []
    for deg, extra, height in ((6, 30, 30), (-12, 30, 30), (52, 44, 44), (-52, 44, 44), (98, 44, 44), (-98, 44, 44)):
        t = math.radians(deg)
        base = boundary_point(t, field)
        direction = base.normalized()
        pos = base + direction * extra
        cylinder("Tower%d" % deg, (pos.x, pos.y, 0.0), 0.9, height, steel, col, sides=12)
        aim = Vector((0.0, 45.0 if abs(deg) < 40 else 32.0, 0.0))
        top = Vector((pos.x, pos.y, height + 3.0))
        to_field = (aim - top).normalized()
        bank = mesh_object("Lamps%d" % deg, [(-6, 0, -3), (6, 0, -3), (6, 0, 3), (-6, 0, 3)], [(0, 1, 2, 3)], col,
                           uvs=[(0, 0), (1, 0), (1, 1), (0, 1)])
        bank.location = top
        bank.rotation_euler = Vector((0, -1, 0)).rotation_difference(to_field).to_euler()
        assign(bank, lamp)
        back = box("LampBack%d" % deg, (0, 0, 0), (12.4, 0.6, 6.4), steel, col)
        back.location = top - to_field * 0.35
        back.rotation_euler = bank.rotation_euler
        data = bpy.data.lights.new("Flood%d" % deg, "AREA")
        data.shape = "RECTANGLE"
        data.size, data.size_y = 12.0, 6.0
        data.spread = math.radians(85)
        data.energy = lights["tower_energy"]
        data.color = srgb(lights["tower_colour"])[:3]
        light = bpy.data.objects.new("Flood%d" % deg, data)
        light.location = top + to_field * 1.0
        light.rotation_euler = Vector((0, 0, -1)).rotation_difference(to_field).to_euler()
        link(light, col)
        towers.append(light)
    return towers


def walls(field, shading, col, thetas, boards):
    pad = shading.plain("WallPad", "#1a2a4f", roughness=0.75)
    stripe = shading.plain("WallStripe", "#f0c43a", roughness=0.6)
    ribbon("Wall", thetas, [(0.0, 0.0), (0.0, field["fence_height"])], field, pad, col)
    ribbon("WallCap", thetas, [(0.0, field["fence_height"]), (0.0, field["fence_height"] + 0.1), (0.25, field["fence_height"] + 0.1)],
           field, stripe, col)
    led = shading.image("Ribbon", os.path.join(boards, "ribbon.png"), roughness=0.3, emission=2.2, repeat=True)
    # LED ribbon along the upper deck fascia.
    verts, uvs, faces = [], [], []
    pts = [boundary_point(t, field) for t in thetas]
    length = 0.0
    for i, t in enumerate(thetas):
        depth, rise, upper = stand_profile(t)
        p = pts[i]
        a, b = pts[max(i - 1, 0)], pts[min(i + 1, len(pts) - 1)]
        tangent = (b - a).normalized()
        normal = Vector((tangent.y, -tangent.x, 0.0))
        if normal.dot(p) < 0:
            normal = -normal
        if i:
            length += (pts[i] - pts[i - 1]).length
        off = 1.2 + depth - 2.2
        z = field["fence_height"] + 0.3 + rise * depth + 0.4
        q = p + normal * off
        verts += [(q.x, q.y, z), (q.x, q.y, z + 1.6)]
        uvs += [(length / 46.0, 0.0), (length / 46.0, 1.0)]
    for i in range(len(thetas) - 1):
        faces.append((2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1))
    assign(mesh_object("LedRibbon", verts, faces, col, uvs=uvs), led)
    pole = shading.plain("FoulPole", "#f0c43a", roughness=0.4)
    for sx in (-1, 1):
        p = boundary_point(sx * math.pi / 4, field)
        cylinder("FoulPole%d" % sx, (p.x, p.y, 0.0), 0.18, 22.0, pole, col, sides=12)


def sky(cfg):
    s = cfg["sky"]
    world = bpy.data.worlds.new("Dusk")
    bpy.context.scene.world = world
    world.use_nodes = True
    n, l = world.node_tree.nodes, world.node_tree.links
    for node in list(n):
        n.remove(node)
    out = n.new("ShaderNodeOutputWorld")
    coord = n.new("ShaderNodeTexCoord")
    xyz = n.new("ShaderNodeSeparateXYZ")
    l.new(coord.outputs["Generated"], xyz.inputs[0])
    z = xyz.outputs["Z"]
    ramp = n.new("ShaderNodeValToRGB")
    els = ramp.color_ramp.elements
    els[0].position, els[0].color = 0.0, srgb(s["horizon"])
    els[1].position, els[1].color = 0.62, srgb(s["zenith"])
    for pos, key in ((0.07, "middle"), (0.22, "upper")):
        e = els.new(pos)
        e.color = srgb(s[key])
    l.new(_math(n, l, "MAXIMUM", z, 0.0), ramp.inputs["Fac"])
    # Warm glow toward the set sun beyond centre field.
    sun_dir = n.new("ShaderNodeCombineXYZ")
    sun_dir.inputs["X"].default_value, sun_dir.inputs["Y"].default_value, sun_dir.inputs["Z"].default_value = 0.15, 0.99, -0.02
    dot = n.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    l.new(coord.outputs["Generated"], dot.inputs[0])
    l.new(sun_dir.outputs[0], dot.inputs[1])
    glow = _math(n, l, "POWER", _math(n, l, "MAXIMUM", dot.outputs["Value"], 0.0), 6.0)
    low = _math(n, l, "SUBTRACT", 1.0, _math(n, l, "MINIMUM", _math(n, l, "MULTIPLY", _math(n, l, "MAXIMUM", z, 0.0), 4.0), 1.0))
    glow = _math(n, l, "MULTIPLY", glow, low)
    colour = _mix(n, l, _math(n, l, "MULTIPLY", glow, 0.8), ramp.outputs["Color"], srgb(s["glow"]))
    # Clouds: noise on a high plane seen through the dome, thinning toward the horizon.
    zc = _math(n, l, "ADD", _math(n, l, "MAXIMUM", z, 0.0), 0.06)
    px = _math(n, l, "DIVIDE", xyz.outputs["X"], zc)
    py = _math(n, l, "DIVIDE", xyz.outputs["Y"], zc)
    plane = n.new("ShaderNodeCombineXYZ")
    l.new(_math(n, l, "MULTIPLY", px, 0.8), plane.inputs["X"])
    l.new(_math(n, l, "MULTIPLY", py, 1.1), plane.inputs["Y"])
    noise = n.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 0.8
    noise.inputs["Detail"].default_value = 10.0
    noise.inputs["Roughness"].default_value = 0.66
    noise.inputs["Distortion"].default_value = 0.35
    l.new(plane.outputs[0], noise.inputs["Vector"])
    cover = n.new("ShaderNodeMapRange")
    cover.inputs["From Min"].default_value = 0.62 - 0.3 * s["cloud_cover"]
    cover.inputs["From Max"].default_value = 0.62 - 0.3 * s["cloud_cover"] + 0.2
    l.new(noise.outputs["Fac"], cover.inputs["Value"])
    fade = n.new("ShaderNodeMapRange")
    fade.inputs["From Min"].default_value = 0.004
    fade.inputs["From Max"].default_value = 0.05
    l.new(z, fade.inputs["Value"])
    density = _math(n, l, "MULTIPLY", cover.outputs["Result"], fade.outputs["Result"])
    # PB-VISUAL-002-R2: the clouds' own relief (a finer noise) lights their sunward edges and darkens their bodies,
    # so they read against the sky instead of melting into it.
    relief = n.new("ShaderNodeTexNoise")
    relief.inputs["Scale"].default_value = 2.6
    relief.inputs["Detail"].default_value = 6.0
    l.new(plane.outputs[0], relief.inputs["Vector"])
    shade_fac = _math(n, l, "ADD", _math(n, l, "MULTIPLY", glow, 1.2), _math(n, l, "MULTIPLY", low, 0.25))
    shade_fac = _math(n, l, "ADD", shade_fac, _math(n, l, "MULTIPLY", _math(n, l, "SUBTRACT", relief.outputs["Fac"], 0.36), 2.4))
    shade_fac = _math(n, l, "MINIMUM", _math(n, l, "MAXIMUM", shade_fac, 0.0), 1.0)
    lit = _mix(n, l, shade_fac, srgb(s["cloud_shade"]), srgb(s["cloud_lit"]))
    colour = _mix(n, l, density, colour, lit)
    bg = n.new("ShaderNodeBackground")
    bg.inputs["Strength"].default_value = s["strength"]
    l.new(colour, bg.inputs["Color"])
    l.new(bg.outputs[0], out.inputs["Surface"])
    return world


def fill_lights(cfg, col):
    lights = cfg["lights"]
    rim = bpy.data.lights.new("DuskRim", "SUN")
    rim.energy = lights["rim_energy"]
    rim.color = srgb(lights["rim_colour"])[:3]
    rim.angle = math.radians(6)
    obj = bpy.data.objects.new("DuskRim", rim)
    obj.rotation_euler = Vector((0, 0, -1)).rotation_difference(Vector((-0.15, -0.97, -0.18)).normalized()).to_euler()
    link(obj, col)
    fill = bpy.data.lights.new("SkyFill", "SUN")
    fill.energy = lights["fill_energy"]
    fill.color = srgb(lights["fill_colour"])[:3]
    fill.angle = math.radians(40)
    obj = bpy.data.objects.new("SkyFill", fill)
    obj.rotation_euler = Vector((0, 0, -1)).rotation_difference(Vector((0.3, 0.6, -0.75)).normalized()).to_euler()
    link(obj, col)


def render_settings(cfg, samples):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.adaptive_threshold = 0.02
    scene.cycles.use_denoising = True
    scene.cycles.denoiser = "OPENIMAGEDENOISE"
    scene.cycles.max_bounces = 6
    scene.cycles.diffuse_bounces = 3
    scene.cycles.glossy_bounces = 2
    scene.cycles.transparent_max_bounces = 8
    scene.cycles.blur_glossy = 1.0
    scene.cycles.sample_clamp_indirect = 8.0
    scene.view_settings.view_transform = "AgX"
    try:
        scene.view_settings.look = cfg["render"].get("look", "AgX - Medium High Contrast")
    except TypeError:
        pass
    scene.view_settings.exposure = cfg["lights"]["exposure"]
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.film_transparent = False


def camera(name, spec, col):
    data = bpy.data.cameras.new(name)
    data.sensor_fit = "VERTICAL"
    data.angle = math.radians(spec["fov"])
    data.clip_start = 0.1
    data.clip_end = 2000.0
    cam = bpy.data.objects.new(name, data)
    cam.location = spec["position"]
    direction = Vector(spec["target"]) - Vector(spec["position"])
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    link(cam, col)
    return cam


def build(cfg, work_dir, samples=None):
    """Builds the whole park. Returns a dict of handy objects."""
    scene = reset()
    field = cfg["field"]
    textures_dir = os.path.join(work_dir, "field")
    if not os.path.exists(os.path.join(textures_dir, "field_far.png")):
        raise SystemExit("run paint_field.py first (missing %s)" % textures_dir)
    bounds = json.load(open(os.path.join(textures_dir, "field_bounds.json")))
    boards = os.path.join(work_dir, "boards")
    paint_boards(boards)
    shading = Shading(cfg)
    park = collection("Park")
    lights = collection("Lights")
    cams = collection("Cameras")
    ground_obj = ground(shading, {"far": os.path.join(textures_dir, "field_far.png"),
                                  "near": os.path.join(textures_dir, "field_near.png")}, bounds, park)
    mound(field, ground_obj.data.materials[0], park)
    furniture(field, shading, park)
    thetas = [math.radians(d) for d in np.linspace(-180, 180, 361)]
    walls(field, shading, park, thetas, boards)
    bowl(field, shading, park, thetas)
    crowd(field, shading, park, thetas)
    scoreboard(field, shading, park, boards)
    light_towers(field, shading, park, boards, cfg)
    fill_lights(cfg, lights)
    sky(cfg)
    render_settings(cfg, samples or cfg["render"]["samples"])
    cameras = {name: camera(name, spec, cams) for name, spec in cfg["cameras"].items()}
    return {"scene": scene, "cameras": cameras, "shading": shading, "ground": ground_obj, "park": park}


def project(scene, cam, point, size):
    from bpy_extras.object_utils import world_to_camera_view
    co = world_to_camera_view(scene, cam, Vector(point))
    return [round(co.x * size[0], 2), round((1.0 - co.y) * size[1], 2), round(co.z, 4)]
