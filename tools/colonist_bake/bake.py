"""Render one animated GLB to side-view PNG frames with a transparent background.

Story 009 (#29). The 3D files stay outside the repo; only the packed 2D sheet
goes into the game. Run once per colonist and clip, then pack.py:

    blender -b --factory-startup -P bake.py -- <in.glb> <out_dir> <clip> <frames> [share]

share: part of the clip to use, for a clip that holds several loops (default 1).
clip: any name (upright) or "lie" (turned so the head points right).
Every clip uses the same camera, so all frames share one scale and floor line.
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

CELL = 384  # Rendered at 2x; pack.py halves it.
VIEW_METERS = 2.2  # World height covered by one cell.
FLOOR_FROM_BOTTOM = 0.15  # Metres between the cell bottom and the floor.
TURN_TO_CAMERA = 58.0  # Degrees, so both eyes show in side view.
LYING_ROLL = 55.0  # Degrees a lying body rolls to the camera, so the face shows.
LIFT = 0.78  # Gamma on the texture: opens up black clothes.
SHADE = 0.72  # Brightness of the shadow tone; the lit tone is 1.0.


def find_bone(armature, *names):
    for bone in armature.pose.bones:
        if bone.name.lower().split(":")[-1] in names:
            return bone
    raise SystemExit(f"no bone {names} in {[b.name for b in armature.pose.bones]}")


def world_head(armature, bone):
    return armature.matrix_world @ bone.head


def lowest_z(meshes):
    graph = bpy.context.evaluated_depsgraph_get()
    low = math.inf
    for obj in meshes:
        evaluated = obj.evaluated_get(graph)
        mesh = evaluated.to_mesh()
        world = evaluated.matrix_world
        low = min(low, min((world @ v.co).z for v in mesh.vertices))
        evaluated.to_mesh_clear()
    return low


def add_sun(scene, energy, rotation):
    light = bpy.data.lights.new("sun", "SUN")
    light.energy = energy
    light.angle = 0.2
    obj = bpy.data.objects.new("sun", light)
    obj.rotation_euler = [math.radians(a) for a in rotation]
    scene.collection.objects.link(obj)


def make_toon(material):
    """Two flat tones of the model's own colour texture, like anime cels."""
    tree = material.node_tree
    nodes, links = tree.nodes, tree.links
    principled = next((n for n in nodes if n.type == "BSDF_PRINCIPLED"), None)
    output = next((n for n in nodes if n.type == "OUTPUT_MATERIAL"), None)
    if principled is None or output is None:
        raise SystemExit(f"material {material.name}: no Principled BSDF to convert")
    base = principled.inputs["Base Color"]
    diffuse = nodes.new("ShaderNodeBsdfDiffuse")
    to_rgb = nodes.new("ShaderNodeShaderToRGB")
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.30
    ramp.color_ramp.elements[0].color = (SHADE * 0.95, SHADE * 0.95, SHADE * 1.1, 1.0)
    ramp.color_ramp.elements[1].position = 0.36
    ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    tint = nodes.new("ShaderNodeVectorMath")
    tint.operation = "MULTIPLY"
    tint.inputs[1].default_value = base.default_value[:3]
    emission = nodes.new("ShaderNodeEmission")
    links.new(diffuse.outputs[0], to_rgb.inputs[0])
    links.new(to_rgb.outputs[0], ramp.inputs[0])
    links.new(ramp.outputs[0], tint.inputs[0])
    if base.is_linked:
        lift = nodes.new("ShaderNodeGamma")
        lift.inputs["Gamma"].default_value = LIFT
        links.new(base.links[0].from_socket, lift.inputs["Color"])
        links.new(lift.outputs[0], tint.inputs[1])
    links.new(tint.outputs[0], emission.inputs["Color"])
    links.new(emission.outputs[0], output.inputs["Surface"])


def main():
    source, out_dir, clip, count, *share = sys.argv[sys.argv.index("--") + 1:]
    count = int(count)
    os.makedirs(out_dir, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=source)
    scene = bpy.context.scene
    armature = next(o for o in scene.objects if o.type == "ARMATURE")
    meshes = [o for o in scene.objects if o.type == "MESH" and o.find_armature()]
    for obj in scene.objects:
        if obj.type == "MESH" and obj not in meshes:
            obj.hide_render = True

    for material in {slot.material for obj in meshes for slot in obj.material_slots if slot.material}:
        make_toon(material)

    first, last = armature.animation_data.action.frame_range
    last = first + (last - first) * float(share[0] if share else 1.0)
    hips = find_bone(armature, "hips", "pelvis")
    head = find_bone(armature, "head")

    # Loops: the last key equals the first, so do not sample it twice.
    times = [first + (last - first) * i / count for i in range(count)]

    root = bpy.data.objects.new("root", None)
    scene.collection.objects.link(root)
    for obj in [o for o in scene.objects if o.parent is None and o is not root]:
        obj.parent = root

    # The camera looks along +X, so screen right is -Y: where glTF models face.
    turn = math.radians(-TURN_TO_CAMERA)
    if clip == "lie":
        scene.frame_set(int(times[0]))
        body = world_head(armature, head) - world_head(armature, hips)
        turn = math.radians(-90.0) - math.atan2(body.y, body.x)
    rotation = Matrix.Rotation(turn, 4, "Z")
    if clip == "lie":
        rotation = Matrix.Rotation(math.radians(-LYING_ROLL), 4, "Y") @ rotation

    camera_data = bpy.data.cameras.new("camera")
    camera_data.type = "ORTHO"
    camera_data.ortho_scale = VIEW_METERS
    camera = bpy.data.objects.new("camera", camera_data)
    camera.location = (-10.0, 0.0, VIEW_METERS / 2.0 - FLOOR_FROM_BOTTOM)
    camera.rotation_euler = (math.radians(90.0), 0.0, math.radians(-90.0))
    scene.collection.objects.link(camera)
    scene.camera = camera

    # One key light from the camera side; the toon ramp makes the second tone.
    add_sun(scene, 3.0, (50.0, 0.0, -60.0))

    engines = scene.render.bl_rna.properties["engine"].enum_items.keys()
    scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in engines else "BLENDER_EEVEE_NEXT"
    scene.render.film_transparent = True
    scene.render.resolution_x = scene.render.resolution_y = CELL
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"

    # One floor height for the whole clip, so feet do not jitter.
    root.matrix_world = rotation
    floor = math.inf
    for time in times:
        scene.frame_set(int(time), subframe=time % 1.0)
        floor = min(floor, lowest_z(meshes))
    for i, time in enumerate(times):
        scene.frame_set(int(time), subframe=time % 1.0)
        root.matrix_world = rotation
        bpy.context.view_layer.update()
        # Cancel root motion: the game moves the colonist.
        # The hips are about the middle of a lying body too.
        anchor = world_head(armature, hips)
        root.matrix_world = Matrix.Translation(Vector((-anchor.x, -anchor.y, -floor))) @ rotation
        scene.render.filepath = os.path.join(out_dir, f"{clip}_{i:02d}.png")
        bpy.ops.render.render(write_still=True)
    print(f"BAKED {clip} {count} frames, clip {first}-{last}, floor {floor:.3f}")


main()
