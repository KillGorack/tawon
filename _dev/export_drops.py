"""Exports the drops that are 3D models (ItemData.model), each from the .blend its 2D sheet was rendered from, and the
gear over an NPC's head (npcs/quest_marker.tscn). Never saves a .blend.

Run from the project folder:  blender -b -P _dev/export_drops.py

items/models/<item>.glb: 1 m tall, its middle on the origin, posed as in the sheet; the game sizes and turns it.
"""
import math
import os
import bpy
from mathutils import Euler, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
MODELS = os.path.join(HERE, "../items/models")
DROPS = os.path.expanduser("~/dev/blender/renders/Norkelp/Drops")
MAX_FACES = 1200  # an object's: it is a few dozen px tall on screen
os.makedirs(MODELS, exist_ok=True)


def look(material, color, metallic=0.0, roughness=0.4, glow=0.0):
    """Replaces a render material (glass, mirror metal) by a plain one."""
    nodes = bpy.data.materials[material].node_tree.nodes
    nodes.clear()
    bsdf = nodes.new("ShaderNodeBsdfPrincipled")
    out = nodes.new("ShaderNodeOutputMaterial")
    bpy.data.materials[material].node_tree.links.new(bsdf.outputs[0], out.inputs[0])
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Emission Color"].default_value = (*color, 1)
    bsdf.inputs["Emission Strength"].default_value = glow


def export(name, folder=MODELS, only=None, turn=(0, 0, 0), across=None, faces=MAX_FACES):
    """`turn`: degrees, before it is measured. `across`: metres its longest side becomes, instead of 1 m tall."""
    objects = [o for o in bpy.data.objects if o.type == "MESH" and (o.name == only if only else not o.hide_render)]
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.data = obj.data.copy()
        bpy.context.view_layer.objects.active = obj
        for mod in list(obj.modifiers):
            bpy.ops.object.modifier_apply(modifier=mod.name)
        if len(obj.data.polygons) > faces:
            obj.modifiers.new("fewer", "DECIMATE").ratio = faces / len(obj.data.polygons)
            bpy.ops.object.modifier_apply(modifier="fewer")
        world = obj.matrix_world.copy()
        obj.parent = None
        obj.animation_data_clear()
        obj.matrix_world = world
        obj.select_set(True)
        assert obj.select_get(), obj.name + " is hidden in its file, so it would be left out"
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = obj.data.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    obj.data.transform(Euler([math.radians(a) for a in turn], "ZYX").to_matrix().to_4x4())
    corners = [v.co for v in obj.data.vertices]
    low, high = (Vector(f(c[i] for c in corners) for i in range(3)) for f in (min, max))
    size = max(high - low) / across if across else high.z - low.z
    for v in obj.data.vertices:
        v.co = (v.co - (low + high) / 2) / size
    bpy.ops.export_scene.gltf(filepath=os.path.join(folder, name + ".glb"), export_format="GLB", use_selection=True,
                              export_animations=False, export_image_format="JPEG")
    print("DROP", name, len(obj.data.polygons), [m.name for m in obj.data.materials])


def open_blend(name):
    bpy.ops.wm.open_mainfile(filepath=os.path.realpath(os.path.join(DROPS, name)))
    for img in bpy.data.images:
        if img.source == "FILE" and max(img.size) > 256:
            img.scale(256 * img.size[0] // max(img.size), 256 * img.size[1] // max(img.size))


open_blend("key_jeweled.blend")
bpy.data.objects["Inner_Spin"].rotation_euler = (0, 0, 0)
bpy.context.view_layer.update()
look("Material.003", (0.30, 0.69, 0.31), 0.7, 0.3)  # jade, as render_key.py's
look("Gem", (0.8, 0.01, 0.01), 0.0, 0.1, 0.6)
wood = bpy.data.materials["wood"].node_tree.nodes["Principled BSDF"]
wood.inputs["Metallic"].default_value = 0.0
wood.inputs["Roughness"].default_value = 0.5
export("key")

open_blend("coin_factory.blend")
gear = bpy.data.objects["Gear"]  # the Cogpiece's
bpy.context.scene.collection.objects.link(gear)
gear.hide_viewport = gear.hide_select = False
bpy.context.view_layer.update()
gear.hide_set(False)
gear.data.materials.clear()  # quest_marker.gd colours it
export("quest_gear", os.path.join(HERE, "../npcs"), "Gear")

# The computer parts Ned looks for: 1.5 m across their longest side, stood up to be seen from the side as they turn
COMPUTER = os.path.expanduser("~/dev/blender/renders/Computer")
for name, blend, turn in [("computer_case", "CASE", (0, 0, 0)), ("cpu", "CPU", (75, 0, 0)), ("ram", "RAM", (0, 0, 0)),
                          ("storage", "STORAGE", (60, 0, 90)), ("video_card", "Video_Card", (60, 0, 90)),
                          ("power_supply", "Power_Supply", (0, 0, 0))]:
    open_blend(os.path.join(COMPUTER, blend + ".blend"))
    if name == "computer_case":
        bpy.data.objects.remove(bpy.data.objects["Glass"])  # its open side: the board shows
        look("housing", (0.72, 0.75, 0.82), 0.0, 0.5)  # white, as in the sheet; the file has it red
    if name == "cpu":  # mirrors in the file: black without a room to reflect
        for board in ["cboard", "cboard.001", "Board", "Board.001"]:
            bsdf = bpy.data.materials[board].node_tree.nodes["Principled BSDF"]
            bsdf.inputs["Metallic"].default_value = 0.0
            bsdf.inputs["Roughness"].default_value = 0.35
            if board.startswith("Board"):
                bsdf.inputs["Base Color"].default_value = (0.0, 0.25, 0.2, 1)
    export(name, turn=turn, across=1.5, faces=5000)
