"""Build the two original PB-UX-003 articulated character kits with Blender."""
from math import cos, pi, sin
from pathlib import Path

import bpy


OUTPUT = Path(__file__).resolve().parents[1] / "assets/characters/motion_lab"


def material(name, color, gloss=0.52):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1.0)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = mat.diffuse_color
    shader.inputs["Roughness"].default_value = gloss
    return mat


def profile(name, rings, mat, segments=24):
    """Smooth hand-authored elliptical cross sections in Blender Z-up coordinates."""
    vertices = [(rx * cos(k * 2 * pi / segments), shift + ry * sin(k * 2 * pi / segments), z)
                for z, rx, ry, shift in rings for k in range(segments)]
    faces = [tuple(reversed(range(segments)))]
    for row in range(len(rings) - 1):
        for k in range(segments):
            index = row * segments + k
            next_index = row * segments + (k + 1) % segments
            faces.append((index, next_index, next_index + segments, index + segments))
    faces.append(tuple(range(len(vertices) - segments, len(vertices))))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    for face in mesh.polygons:
        face.use_smooth = len(face.vertices) == 4
    return obj


def oval(name, center, scale, mat):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, location=center)
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    obj.data.materials.append(mat)
    for face in obj.data.polygons:
        face.use_smooth = True
    return obj


def piping(name, points, radius, mat):
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "3D"
    curve.resolution_u = 8
    curve.bevel_depth = radius
    curve.bevel_resolution = 1
    spline = curve.splines.new("POLY")
    spline.points.add(len(points) - 1)
    for point, coordinate in zip(spline.points, points):
        point.co = (*coordinate, 1)
    obj = bpy.data.objects.new(name, curve)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    return obj


def join(name, pieces):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in pieces:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0]
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    bpy.context.scene.cursor.location = (0, 0, 0)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return obj


def make_helmet(pitcher, jersey, trim, skin, ink, white):
    shell = profile("Helmet shell", [
        (.32, .38, .33, .021), (.47, .45, .39, .024), (.65, .43, .38, .03),
        (.81, .36, .33, .038), (.94, .20, .21, .042), (.985, .04, .06, .042),
    ], jersey)
    brim = profile("Visor", [
        (.341, .26, .17, -.31), (.359, .37, .25, -.34),
        (.388, .40, .26, -.33), (.411, .33, .20, -.32),
    ], jersey)
    rim = piping("Visor edge", [(k * .045, -.58 + k * k * .0017, .362) for k in range(-7, 8)], .013, trim)
    face = profile("Sculpted cheeks", [
        (.014, .115, .128, -.10), (.065, .24, .231, -.072), (.17, .335, .301, -.046),
        (.30, .368, .325, -.025), (.47, .351, .321, -.005), (.61, .273, .228, .02),
    ], skin)
    parts = [shell, face, brim, rim, oval("Nose", (0, -.366, .213), (.067, .062, .05), skin)]
    parts.extend(oval("Ear", (side * .35, -.01, .205), (.09, .073, .114), skin) for side in (-1, 1))
    for side in (-1, 1):
        parts.append(oval("Eye white", (side * .126, -.323, .272), (.079, .044, .071), white))
        parts.append(oval("Pupil", (side * .124, -.360, .267), (.038, .021, .049), ink))
        parts.append(oval("Eye glint", (side * .124 - .014, -.379, .292), (.012, .007, .014), white))
        parts.append(piping("Brow", [(side * .06, -.359, .333), (side * .13, -.349, .360),
                                    (side * .21, -.325, .343)], .019, ink))
    parts.append(piping("Smile", [(-.068, -.313, .133), (0, -.338, .119), (.07, -.309, .141)], .012, ink))
    # A fitted nape and directional locks remain visible from the catcher camera.
    hair = material("Espresso hair", (.054, .024, .031))
    parts.append(oval("Nape", (0, .115, .28), (.356, .238, .20), hair))
    for i in range(-3, 4):
        x = i * .082
        lock = profile("Feathered lock", [(0, .007, .009, 0), (.075, .058, .038, 0),
                       (.17, .076, .048, 0), (.25, .049, .038, 0)], hair, 12)
        lock.location = (x, .294 - .10 * abs(i) / 3, .095 + .022 * abs(i))
        lock.rotation_euler.y = -.25 + .055 * i
        parts.append(lock)
    for side in (-1, 1):
        parts.append(oval("Temple", (side*.314, -.133, .30), (.046, .108, .095), hair))
    # Stitched wing badge, custom cap mark and rear helmet vents.
    parts.append(piping("Crown badge", [(-.087,-.349,.56),(-.058,-.361,.68),
                        (.042,-.370,.65),(.063,-.365,.61),(-.036,-.371,.59)], .019, trim))
    for side in (-1, 1):
        parts.append(piping("Shell panel", [(side*.11,.082,.965),(side*.18,.221,.879),
                            (side*.24,.306,.73),(side*.256,.318,.57)], .009, trim))
        if not pitcher:
            parts.append(oval("Rear air vent",(side*.158,.366,.529),(.054,.020,.024), ink))
    if not pitcher:
        parts.append(oval("Ear guard", (-.391, -.081, .241), (.086, .197, .218), jersey))
        parts.append(oval("Guard fastener", (-.467, -.075, .255), (.012, .043, .043), ink))
        parts.append(piping("Helmet rear trim", [(-.34, .206, .38), (-.21, .335, .354),
                                               (0, .397, .347), (.23, .334, .356), (.34, .211, .38)], .014, trim))
    else:
        parts.append(piping("Cap seam", [(0, -.314, .57), (0, -.273, .776), (0, -.143, .913), (0, .040, .983)], .012, trim))
    return join("Head", parts)


def skin_uniform(kit, trim, skin, pants):
    """Bind continuous fabric and skin across both elbows and knees in Godot Y-up rest space."""
    armature = bpy.data.armatures.new("Diamond bones")
    rig = bpy.data.objects.new("UniformRig", armature)
    bpy.context.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    rig.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    limbs = [("UpperArm", "Forearm", .32, .31), ("Thigh", "Shin", .32, .28)]
    for side in ("L", "R"):
        for first, second, upper, lower in limbs:
            parent = armature.edit_bones.new(first + side)
            parent.head, parent.tail = (0, 0, 0), (0, 0, upper)
            child = armature.edit_bones.new(second + side)
            child.head, child.tail = parent.tail, (0, 0, upper + lower)
            child.parent = parent
            child.use_connect = True
    bpy.ops.object.mode_set(mode="OBJECT")
    for side in ("L", "R"):
        for first, second, upper, lower in limbs:
            arm = first == "UpperArm"
            if arm:
                rings = [(-.045,.086,.09,0),(.005,.131,.128,0),(.075,.148,.135,0),
                         (.16,.126,.119,0),(.205,.121,.116,0),(.221,.123,.117,0),
                         (.234,.109,.101,0),(.25,.090,.088,0),(.285,.090,.086,0),
                         (.32,.085,.082,0),(.35,.085,.082,0),(.395,.096,.090,0),
                         (.49,.087,.081,0),(.57,.069,.067,0),(.645,.059,.055,0)]
                obj = profile("Shirt sleeve and arm "+side, rings, kit, 20)
                obj.data.materials.append(trim)
                obj.data.materials.append(skin)
            else:
                rings = [(-.052,.128,.126,0),(.038,.159,.151,0),(.132,.156,.149,0),
                         (.22,.143,.131,0),(.268,.123,.121,0),(.30,.118,.116,0),
                         (.32,.119,.119,-.008),(.347,.115,.111,-.006),(.373,.108,.109,0),
                         (.431,.111,.109,0),(.505,.09,.096,0),(.552,.08,.084,0),(.61,.074,.078,0)]
                obj = profile("Uniform trousers "+side, rings, pants, 20)
                obj.data.materials.append(trim)
                obj.data.materials.append(kit)
            for face in obj.data.polygons:
                z = face.center.z
                if arm:
                    face.material_index = 2 if z > .234 else int(.205 < z < .221)
                elif z > .545:
                    face.material_index = 2
                elif face.center.x > .08 and abs(face.center.y) < .022:
                    face.material_index = 1
            a = obj.vertex_groups.new(name=first + side)
            b = obj.vertex_groups.new(name=second + side)
            for v in obj.data.vertices:
                t = min(1.0, max(0.0, (v.co.z - upper + .062) / .124))
                w = t*t*(3-2*t)
                if w < 1:
                    a.add([v.index], 1-w, "REPLACE")
                if w > 0:
                    b.add([v.index], w, "REPLACE")
            obj.parent = rig
            mod = obj.modifiers.new("Cloth joints", "ARMATURE")
            mod.object = rig


def build(pitcher):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    ink = material("Midnight ink", (.016, .029, .070))
    kit = material("Crimson jersey" if pitcher else "Cobalt jersey",
                   (.58, .044, .073) if pitcher else (.03, .116, .33), .38)
    trim = material("Cream piping" if pitcher else "Gold piping",
                    (.96, .66, .30) if pitcher else (.94, .58, .09))
    skin = material("Warm skin", (.76, .36, .17))
    pants = material("Pearl uniform", (.89, .91, .94))
    white = material("Ivory", (.95, .91, .78))
    leather = material("Glove leather", (.35, .117, .042))

    make_helmet(pitcher, kit, trim, skin, ink, white)
    torso = profile("Fitted jersey", [
        (-.065, .26, .155, .015), (.06, .27, .175, .016), (.27, .306, .204, -.006),
        (.424, .338, .188, -.012), (.49, .221, .150, .003), (.535, .119, .124, .004),
    ], kit)
    pieces = [torso, profile("Tailored seat", [(-.154,.183,.141,.021),(-.119,.247,.160,.020),
              (-.064,.260,.166,.016),(-.02,.255,.161,.015)], pants), profile("Belt", [(-.068, .264, .167, .013), (-.015, .271, .174, .013)], ink),
              oval("Buckle", (0, -.162, -.037), (.062, .025, .036), trim),
              piping("Button placket", [(0, -.147, .483), (0, -.200, .29), (0, -.166, .034)], .012, trim),
              piping("Collar", [(-.12, -.107, .506), (-.081, -.150, .478), (0, -.147, .452),
                                (.081, -.150, .478), (.12, -.107, .506)], .018, trim)]
    for side in (-1, 1):
        pieces.append(piping("Jersey panel", [(side * .243, .079, .393), (side * .255, .121, .19),
                                             (side * .226, .111, .035)], .015, trim))
    for z, y in [(.37, -.200), (.29, -.205), (.20, -.201), (.10, -.189)]:
        pieces.append(oval("Button", (-.025, y, z), (.012, .009, .014), white))
    # Angular sewn numerals on the back, readable during the turn.
    for points in [[(-.132,.31),(-.077,.36),(-.077,.116)],[(.012,.35),(.148,.35),(.047,.116)]]:
        seam = [(-x, .192 if z > .2 else .181, z) for x,z in points]
        pieces.append(piping("Number border", seam, .026, ink))
        pieces.append(piping("Number face", [(x,y+.013,z) for x,y,z in seam], .018, trim))
    join("Torso", pieces)

    skin_uniform(kit, trim, skin, pants)
    for side in ("L", "R"):
        join(f"Shoe{side}", [
            profile("Cleat upper", [(0, .106, .187, -.091), (.05, .117, .201, -.093),
                                    (.10, .107, .171, -.085), (.165, .085, .094, -.021)], ink),
            profile("Sole", [(.008, .112, .195, -.093), (.038, .118, .207, -.092)], white),
            piping("Cleat stripe", [(-.09, -.123, .088), (-.096, -.061, .096), (-.091, -.028, .115)], .013, trim),
            piping("Lace", [(-.052, -.161, .104), (.051, -.155, .111)], .012, white),
        ])
        finger_mat = skin if pitcher else white
        join(f"Hand{side}", [oval("Palm", (0, 0, .015), (.078, .071, .091), finger_mat),
                             oval("Thumb", (.057, -.019, .024), (.033, .032, .056), finger_mat)])

    glove = [oval("Glove pocket", (0, -.011, .017), (.174, .100, .161), leather)]
    for index in range(4):
        glove.append(oval("Finger stall", ((index - 1.5) * .074, -.026, .105),
                          (.046, .078, .112 - index * .006), leather))
    glove.append(piping("Glove lacing", [(-.14, -.090, -.02), (-.10, -.105, .094), (0, -.111, .147),
                                         (.11, -.094, .103), (.145, -.086, -.011)], .012, trim))
    join("Glove", glove)
    wood = material("Ash bat", (.81, .40, .13), .37)
    profile("Bat", [(0, .050, .050, 0), (.045, .050, .050, 0), (.061, .026, .026, 0),
                     (.36, .032, .032, 0), (.71, .051, .051, 0), (1.08, .068, .068, 0),
                     (1.35, .066, .066, 0), (1.43, .049, .049, 0)], wood)
    tape = profile("Grip tape", [(.077, .031, .031, 0), (.352, .035, .035, 0)], ink)
    join("Bat", [bpy.data.objects["Bat"], tape])

    output = OUTPUT / ("crimson_pitcher.glb" if pitcher else "cobalt_batter.glb")
    bpy.ops.export_scene.gltf(filepath=str(output), export_format="GLB", export_materials="EXPORT")


OUTPUT.mkdir(parents=True, exist_ok=True)
for variant in (False, True):
    build(variant)
