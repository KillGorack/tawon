"""Exports the monsters, each from its own .blend, to monsters/. Never saves a .blend.

Run from the project folder:  blender -b -P _dev/export_monsters.py
(add  -- scorpion  for one of them: spider, scorpion, crystal_bug, insolitus, tank)

The walkers become one mesh on their bones with the clip `walk` (insolitus: `idle` and `strike` too). The tank is two pieces: `hull`, and `turret` (with its
barrel) on its own pivot, so the game can turn it. All face -Y here, +Z in Godot, standing on the floor.
"""
import math
import os
import sys
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
NORKELP = os.path.expanduser("~/dev/blender/renders/Norkelp/Monsters")
BUG = os.path.expanduser("~/dev/blender/renders/Rainbow Crystal Bug/buggy_rigged.blend")
TEXTURE = 512  # px, at most
FIRST, LAST = 1, 13  # frames of the walk

# scale: its size in the 2D game: metres its sprite's frame is across, by the units its camera saw in it
# turn: degrees from the way it faces in its .blend to -Y; detail: share of the triangles kept in pieces over 300 points
# clips: {its name in the game: (its action's name, its last frame)}, if it has more than the walk; centred: its rig already stands on the floor, its middle on the origin
WALKERS = {
    "spider": dict(blend=NORKELP + "/Spider/spider.blend", rig="Armature", scale=0.2456, turn=0, detail=0.25),
    "scorpion": dict(blend=NORKELP + "/Scorpion/scorpion_rigged.blend", rig="ScorpionRig", scale=2 / 11.4, turn=180, detail=0.3),
    "crystal_bug": dict(blend=BUG, rig="BugRig", scale=2 / 23.6, turn=180, detail=1.0),
    "insolitus": dict(blend=NORKELP + "/Insolitus/insolitus_rigged.blend", rig="InsolitusRig", scale=0.42, turn=0, detail=0.12,
                      clips={"walk-loop": ("Walk", 73), "idle-loop": ("Idle", 73), "strike": ("Strike", 42)}, centred=True),
}
TANK_SCALE = 0.268
TANK_TURN = -90


def plain(name, color, rough, metal=0.0, glow=0.0):
    """A material that exports, in place of one made of nodes that don't (Glass, Glossy, mixes)."""
    material = bpy.data.materials[name]
    nodes, links = material.node_tree.nodes, material.node_tree.links
    nodes.clear()
    bsdf, out = nodes.new("ShaderNodeBsdfPrincipled"), nodes.new("ShaderNodeOutputMaterial")
    bsdf.inputs["Base Color"].default_value = bsdf.inputs["Emission Color"].default_value = (*color, 1)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    bsdf.inputs["Emission Strength"].default_value = glow
    links.new(bsdf.outputs[0], out.inputs[0])


def spider(meshes):
    plain("Glass", (0.5, 0.02, 0.01), 0.05)
    plain("steel", (0.28, 0.28, 0.28), 0.15, 1.0)
    for obj in meshes:  # the legs' five materials are the same gun metal
        for slot in obj.material_slots:
            if slot.material and slot.material.name in ("Material.003", "Material.004", "Material.005", "Material.006"):
                slot.material = bpy.data.materials["Material.001"]


def scorpion(_meshes):
    plain("Tintable", (0.05, 0.043, 0.04), 0.3, 0.85)  # a little lighter than its own: there is less here to reflect
    plain("eyes", (0.0, 0.0, 0.0), 0.2)


def crystal_bug(meshes):
    plain("Material", (0.012, 0.014, 0.018), 0.65, 0.0)  # black glass, but no mirror: its flat back flashed white
    plain("Wing Rainbow", (1.0, 1.0, 1.0), 0.15)  # drawn by monsters/wing.gdshader, from where on the wing it is:
    for obj in meshes:
        if obj.name in ("Gem.004", "Gem.005"):
            points = [v.co for v in obj.data.vertices]
            low = [min(p[i] for p in points) for i in (0, 1)]
            size = [max(p[i] for p in points) - low[i] for i in (0, 1)]
            layer = obj.data.uv_layers.active or obj.data.uv_layers.new()
            for loop in obj.data.loops:
                p = obj.data.vertices[loop.vertex_index].co
                layer.data[loop.index].uv = [(p[i] - low[i]) / size[i] for i in (0, 1)]


def insolitus(meshes):
    for obj in meshes:  # grey until he has materials of his own
        if not any(slot.material for slot in obj.material_slots):
            grey = bpy.data.materials.get("Grey") or bpy.data.materials.new("Grey")
            grey.use_nodes = True
            plain("Grey", (0.3, 0.3, 0.32), 0.45)
            obj.data.materials.clear()
            obj.data.materials.append(grey)
        if obj.name == "Icosphere":  # his head: materials of its own, called Head, that the game can light up (insolitus.gd)
            for slot in obj.material_slots:
                if slot.material:
                    slot.material = slot.material.copy()
                    slot.material.name = "Head"


def save(objects, name):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.hide_viewport = False
        obj.hide_set(False)
        obj.select_set(True)
        assert obj.select_get(), obj.name + " is hidden in its file, so it would be left out"
    for img in bpy.data.images:
        if img.source == "FILE" and max(img.size) > TEXTURE:
            img.scale(TEXTURE, TEXTURE)
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(HERE, "../monsters", name + ".glb"), export_format="GLB", use_selection=True,
        export_force_sampling=True, export_animation_mode="ACTIONS", export_anim_slide_to_zero=True)
    print("MONSTER", name, sum(len(o.data.vertices) for o in objects if o.type == "MESH"), "points")


def join(objects, name):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = obj.data.name = name
    return obj


def export_walker(name, blend, rig, scale, turn, detail, clips=None, centred=False):
    bpy.ops.wm.open_mainfile(filepath=os.path.realpath(blend))
    scene = bpy.context.scene
    rig = bpy.data.objects[rig]
    meshes = [o for o in bpy.data.objects if o.type == "MESH" and o.parent == rig]
    globals()[name](meshes)
    clips = clips or {"walk-loop": (rig.animation_data.action.name, LAST)}
    last = clips["walk-loop"][1]

    # Where it stands: lowest point of the walk on the floor, middle of its reach at the origin
    low, spots = 1e9, []
    for frame in range(FIRST, last + 1):
        scene.frame_set(frame)
        for obj in meshes:
            for corner in obj.bound_box:
                p = obj.matrix_world @ Vector(corner)
                low = min(low, p.z)
                spots.append(p)
    mid = [(min(p[i] for p in spots) + max(p[i] for p in spots)) / 2 for i in (0, 1)]
    if centred:
        low, mid = (rig.matrix_world @ rig.data.bones["root"].head_local).z, (0, 0)

    # One skinned mesh: every piece follows its bone completely
    rig.data.pose_position = "REST"
    bpy.context.view_layer.update()
    for obj in meshes:
        world, bone = obj.matrix_world.copy(), obj.parent_bone
        obj.data = obj.data.copy()
        obj.parent = None
        obj.matrix_world = world
        obj.vertex_groups.clear()
        obj.vertex_groups.new(name=bone).add(range(len(obj.data.vertices)), 1.0, "REPLACE")
        if len(obj.data.vertices) > 300 and detail < 1.0:
            obj.modifiers.new("less", "DECIMATE").ratio = detail
    body = join(meshes, name)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    body.parent = rig
    body.matrix_parent_inverse = rig.matrix_world.inverted()
    body.modifiers.new("rig", "ARMATURE").object = rig
    rig.data.pose_position = "POSE"

    # The clips as they look (feet that follow a control included); one that loops has its first frame again at the end
    looks = {}
    for clip, (action, end) in clips.items():
        rig.animation_data.action = bpy.data.actions[action]
        frames = list(range(FIRST, end + (1 if name == "spider" else 0))) + [FIRST] if clip.endswith("-loop") else range(FIRST, end + 1)
        looks[clip] = []
        for frame in frames:
            scene.frame_set(frame)
            looks[clip].append({b.name: b.matrix.copy() for b in rig.pose.bones})
    for bone in rig.pose.bones:
        for constraint in list(bone.constraints):
            bone.constraints.remove(constraint)
    for action in list(bpy.data.actions):
        bpy.data.actions.remove(action)
    for clip, poses in looks.items():
        rig.animation_data.action = bpy.data.actions.new(clip)
        for i, pose in enumerate(poses):
            for bone in rig.pose.bones:  # parents first
                bone.rotation_mode = "QUATERNION"
                if bone.parent:
                    bone.matrix_basis = bone.bone.convert_local_to_pose(
                        pose[bone.name], bone.bone.matrix_local, parent_matrix=pose[bone.parent.name],
                        parent_matrix_local=bone.parent.bone.matrix_local, invert=True)
                else:
                    bone.matrix_basis = bone.bone.convert_local_to_pose(pose[bone.name], bone.bone.matrix_local, invert=True)
                for channel in ("location", "rotation_quaternion", "scale"):
                    bone.keyframe_insert(channel, frame=i + 1)

    holder = bpy.data.objects.new(name + "_holder", None)
    scene.collection.objects.link(holder)
    rig.parent = holder
    holder.matrix_world = (Matrix.Rotation(math.radians(turn), 4, "Z") @ Matrix.Scale(scale, 4)
                           @ Matrix.Translation((-mid[0], -mid[1], -low)))
    save([holder, rig, body], name)


def export_tank():
    bpy.ops.wm.open_mainfile(filepath=os.path.realpath(NORKELP + "/Tank/lightning.blend"))
    for obj in list(bpy.data.objects):
        obj.animation_data_clear()
    for action in list(bpy.data.actions):
        bpy.data.actions.remove(action)
    body, turret = bpy.data.objects["Empty"], bpy.data.objects["Turret"]
    body.rotation_euler = turret.rotation_euler = (0, 0, 0)
    plain("HoverPad", (0.0, 1.0, 0.46), 0.5, 0.0, 3.0)  # its own 50 and 250 would drown the screen
    plain("Material", (1.0, 1.0, 0.0), 0.5, 0.0, 3.0)
    nodes = bpy.data.materials["Cammo"].node_tree.nodes  # its half-strength green, as the one mix a .glb can carry
    mix = next(n for n in nodes if n.type == "MIX")
    green = next(n for n in nodes if n.type == "RGB").outputs[0].default_value
    links = bpy.data.materials["Cammo"].node_tree.links
    image = next(l.from_socket for l in links if l.to_node == mix and l.from_node.type == "TEX_IMAGE")
    links.new(image, mix.inputs[6])
    for link in [l for l in links if l.to_socket == mix.inputs[7]]:
        links.remove(link)
    mix.inputs[0].default_value = 1.0
    mix.inputs[7].default_value = [0.5 + 0.5 * v for v in green]
    bpy.context.view_layer.update()

    place = Matrix.Rotation(math.radians(TANK_TURN), 4, "Z") @ Matrix.Scale(TANK_SCALE, 4)
    pivot = place @ turret.matrix_world.translation
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    low = min((place @ o.matrix_world @ v.co).z for o in meshes for v in o.data.vertices)
    lift = Matrix.Translation((0, 0, 0.12 - low))  # hovering
    turret_parts = [turret, *turret.children_recursive]
    for obj in meshes:
        world = obj.matrix_world.copy()
        obj.parent = None
        obj.matrix_world = lift @ place @ world
    pivot = lift @ pivot
    hull = join([o for o in meshes if o not in turret_parts], "hull")
    top = join(turret_parts, "turret")
    for obj, origin in ((hull, Vector()), (top, pivot)):
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        bpy.context.scene.cursor.location = origin
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    save([hull, top], "tank")


wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [*WALKERS, "tank"]
for monster in wanted:
    if monster == "tank":
        export_tank()
    else:
        export_walker(monster, **WALKERS[monster])
