"""Exports the props that stand in the world, each from its own .blend. Never saves a .blend.

Run from the project folder:  blender -b -P _dev/export_props.py

props/chest.glb: `body` and `lid`, the lid's origin on its hinge (chest.gd turns it).
props/waypoint.glb: the stone disc. Its glyph is props/glyph.png, drawn by glyph.gdshader.
props/barrel.glb, crate.glb, lamp_post.glb: one mesh each, standing on its origin, as big as in the 2D game.
props/hearth.glb: the ring of bricks from "Build Items/Hearth.blend", HEARTH_WIDTH across. Its fire is hearth.gd's.
"""
import math
import os
import bpy
import numpy as np
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
PROPS = os.path.join(HERE, "../props")
NORKELP = os.path.expanduser("~/dev/blender/renders/Norkelp")
RENDERS = os.path.expanduser("~/dev/blender/renders")
PX = 64  # the 2D game's pixels in a metre
MAX_SIZE = 512  # px
HEARTH_WIDTH = 1.2  # m: it stands on one tile
FEWER = {"Barrel": 0.1, "Rivits": 0.1, "Straps": 0.25, "Nails": 0.1, "Sphere": 0.2}  # object -> how many of its faces to keep
os.makedirs(PROPS, exist_ok=True)


def open_blend(path):
    bpy.ops.wm.open_mainfile(filepath=os.path.realpath(os.path.join(NORKELP, path)))
    for img in bpy.data.images:
        if img.source == "FILE" and max(img.size) > MAX_SIZE:
            img.scale(MAX_SIZE * img.size[0] // max(img.size), MAX_SIZE * img.size[1] // max(img.size))


def join(names, name, scale, origin=(0, 0, 0)):
    """One mesh of these objects as they stand, scaled, with its origin at `origin` (before scaling)."""
    bpy.ops.object.select_all(action="DESELECT")
    objects = [bpy.data.objects[n] for n in names]
    for obj in objects:
        obj.hide_set(False)
        obj.data = obj.data.copy()
        if obj.name in FEWER or obj.name.startswith("rivets"):  # thousands of points, a few px each on screen
            mod = obj.modifiers.new("fewer", "DECIMATE")
            mod.ratio = FEWER.get(obj.name, 0.2)
        bpy.context.view_layer.objects.active = obj
        for mod in list(obj.modifiers):
            bpy.ops.object.modifier_apply(modifier=mod.name)
        world = obj.matrix_world.copy()
        obj.parent = None
        obj.animation_data_clear()
        obj.matrix_world = world
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = obj.data.name = name
    bpy.context.scene.cursor.location = origin
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    obj.location = [v * scale for v in obj.location]
    obj.scale = [scale] * 3
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return obj


def export(objects, name):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(PROPS, name + ".glb"), export_format="GLB", use_selection=True,
                              export_animations=False, export_image_format="JPEG")
    print("PROP", name, [len(o.data.vertices) for o in objects])


open_blend("Drops/treasure_chest_02.blend")
scene = bpy.context.scene
lid = bpy.data.objects["Chest_Lid"]
scene.frame_set(82)
opened = lid.matrix_world.to_euler()
scene.frame_set(30)
print("LID", [round(math.degrees(o - s), 1) for o, s in zip(opened, lid.matrix_world.to_euler())], lid.matrix_world.translation)
parts = {"body": [], "lid": []}
for obj in bpy.data.objects:
    if obj.type == "MESH" and not obj.hide_render:
        parts["lid" if obj.parent == lid else "body"].append(obj.name)
hinge = tuple(lid.matrix_world.translation)


def bake_lining(name, frame):
    """Paints the scene's own light, as it is at `frame` (the lid open), onto the felt, which then glows with it: the red
    shows in any world, as in the 2D game's sprite."""
    scene.frame_set(frame)
    obj = bpy.data.objects[name]
    middle = sum((v.co for v in obj.data.vertices), Vector()) / len(obj.data.vertices)
    for face in obj.data.polygons:  # it is seen from inside
        if face.normal.dot(middle - face.center) < 0:
            face.flip()
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(island_margin=0.03)
    bpy.ops.object.mode_set(mode="OBJECT")
    material = obj.data.materials[0]
    nodes, links = material.node_tree.nodes, material.node_tree.links
    image = nodes.new("ShaderNodeTexImage")
    image.image = bpy.data.images.new("lining", 128, 128)
    nodes.active = image
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 128
    bpy.ops.object.bake(type="COMBINED", margin=8)
    bsdf = nodes["Principled BSDF"]
    for link in list(bsdf.inputs["Base Color"].links):
        links.remove(link)
    bsdf.inputs["Base Color"].default_value = (0, 0, 0, 1)
    bsdf.inputs["Specular IOR Level"].default_value = 0.0
    links.new(image.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 1.0
    scene.frame_set(30)


bake_lining("Coin_Bounds", 82)
export([join(parts["body"], "body", 0.42), join(parts["lid"], "lid", 0.42, hinge)], "chest")


def stand(names, name, scale):
    """Exports these objects as one mesh whose lowest point is on the floor."""
    obj = join(names, name, scale)
    bottom = min(v.co.z for v in obj.data.vertices)
    for v in obj.data.vertices:
        v.co.z -= bottom
    export([obj], name)


def dull(*materials):
    """Less shiny than for a render: the player's lantern would turn a flat lid white."""
    for name in materials:
        bpy.data.materials[name].node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.6


open_blend(os.path.join(RENDERS, "Barrels/sessions/Barrel_V03.blend"))
dull("Wood", "Light Wood")
stand(["Barrel", "Bung", "Ends", "Rivits", "Straps"], "barrel", 9.19 / PX)
open_blend(os.path.join(RENDERS, "Crates/sessions/Crate_V03.blend"))
dull("Dark Wood", "Light Wood")
stand(["Inner_Box", "Nails", "Plane", "Sides"], "crate", 8.33 / PX)
open_blend("Props/Lamp-Post.blend")  # without its clear glass, which a .glb can't carry
bpy.data.materials["emmiting.001"].node_tree.nodes["Principled BSDF"].inputs["Emission Color"].default_value = (1, 0.8, 0.5, 1)
stand(["Cube", "Cylinder.001", "Cylinder", "Housing", "Risers", "Torus", "gem", "Sphere"], "lamp_post", 35 / PX)


def shade(material, color):
    """Multiplies its image by a colour, the one way of mixing colours a .glb can carry."""
    nodes, links = bpy.data.materials[material].node_tree.nodes, bpy.data.materials[material].node_tree.links
    mix = nodes.new("ShaderNodeMix")
    mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
    mix.inputs[0].default_value = 1.0
    mix.inputs[7].default_value = (*color, 1.0)
    links.new(nodes["Image Texture"].outputs["Color"], mix.inputs[6])
    links.new(mix.outputs[2], nodes["Principled BSDF"].inputs["Base Color"])


open_blend("waypoint/waypoint.blend")
shade("Tile_Dark", (0.09, 0.11, 0.14))  # as dark as the 2D game's sprite of it
shade("Tile_Light", (0.24, 0.27, 0.31))
export([join(["Cube", "Cylinder"], "stone", 0.85)], "waypoint")
glyph = bpy.data.images["glyph.png"]  # already MAX_SIZE
glyph.file_format = "PNG"
glyph.save(filepath=os.path.join(PROPS, "glyph.png"))


def flip_normal_maps():
    """Its normal maps are DirectX ones, green pointing down; a .glb's points up."""
    done = set()
    for material in bpy.data.materials:
        for node in material.node_tree.nodes if material.node_tree else []:
            if node.type != "NORMAL_MAP":
                continue
            image = node.inputs["Color"].links[0].from_node.image
            node.convention = "OPENGL"
            if image.name in done:
                continue
            done.add(image.name)
            image.colorspace_settings.name = "Non-Color"  # loads it again, full size
            image.scale(MAX_SIZE, MAX_SIZE)
            pixels = np.empty(len(image.pixels), dtype=np.float32)
            image.pixels.foreach_get(pixels)
            pixels[1::4] = 1.0 - pixels[1::4]
            image.pixels.foreach_set(pixels)
            image.update()


open_blend(os.path.join(HERE, "Build Items/Hearth.blend"))
for obj in bpy.data.objects:  # the two stone rings share one material, so its images go in once
    if obj.type == "MESH" and obj.data.materials[0].name == "Stone.001":
        obj.data.materials[0] = bpy.data.materials["Stone"]
flip_normal_maps()
rings = [o.name for o in bpy.data.objects if o.type == "MESH"]
stand(rings, "hearth", HEARTH_WIDTH / max(bpy.data.objects[n].dimensions.x for n in rings))
