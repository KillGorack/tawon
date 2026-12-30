"""Turns the isometric atlas's source into 3D blocks: every shape and every row of atlas.json.
Never saves the .blend.

Run from the project folder:
  blender -b ~/dev/blender/renders/ISO_Tilesheets/Sessions/iso_tileset_factory_native_angle.blend -P _dev/export_tiles.py

Writes tiles/blocks.glb (one mesh per shape, its surfaces named Floor / Walls / Ceiling / Ramp),
tiles/materials/<name>.tres with their images in tiles/textures/, and tiles/rows.json: the atlas's columns and
rows, so a tile keeps the coordinates it has in the 2D game: (column, row).
"""
import json
import os
import re
import sys
import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
TILES = os.path.normpath(os.path.join(HERE, "../tiles"))
PIPELINE = os.path.expanduser("~/dev/blender/renders/ISO_Tilesheets/pipeline")
CELL = 1.4       # metres a block measures
MAX_SIZE = 512   # px: a block is about 130 px wide on screen
PARTS = ("Floor", "Walls", "Ceiling", "Ramp")
LIGHTER = {"sand_dark": 1.8}  # almost black: too dark to see by a lantern. Times its colour, and no metal in it
TREES = {"tree_oak": ("tree.blend", 1.8), "tree_pine": ("tree_evergreen.blend", 1.8)}  # file, times its size

sys.path.insert(0, PIPELINE)
import pbr  # noqa: E402

for folder in ("materials", "textures"):
    os.makedirs(os.path.join(TILES, folder), exist_ok=True)


def save_image(path, name):
    """A copy of an image, at most MAX_SIZE px, in tiles/textures/."""
    if not os.path.isfile(path):  # some .bmp files are .png now
        path = os.path.splitext(path)[0] + ".png"
    img = bpy.data.images.load(path)
    w, h = img.size
    if max(w, h) > MAX_SIZE:
        img.scale(max(1, w * MAX_SIZE // max(w, h)), max(1, h * MAX_SIZE // max(w, h)))
    settings = bpy.context.scene.render.image_settings
    settings.file_format, settings.color_mode, settings.quality = "JPEG", "RGB", 92
    img.file_format = "JPEG"
    img.save(filepath=os.path.join(TILES, "textures", name + ".jpg"), quality=92)
    bpy.data.images.remove(img)
    return f"res://tiles/textures/{name}.jpg"


def from_blend(mat):
    """(maps, opts) of a material made of a Principled BSDF and image textures."""
    maps, opts = {}, {}
    nodes = mat.node_tree.nodes
    bsdf = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")

    def image(socket):
        todo = [l.from_node for l in socket.links]
        while todo:
            node = todo.pop()
            if node.type == "TEX_IMAGE":
                return bpy.path.abspath(node.image.filepath)
            todo += [l.from_node for s in node.inputs for l in s.links]

    maps["base"] = image(bsdf.inputs["Base Color"])
    maps["normal"] = image(bsdf.inputs["Normal"])
    maps["emission"] = image(bsdf.inputs["Emission Strength"])  # where it glows, in its own colour
    opts["roughness"] = bsdf.inputs["Roughness"].default_value
    opts["metallic"] = bsdf.inputs["Metallic"].default_value
    strengths = [n.inputs["Strength"].default_value for n in nodes if n.type == "NORMAL_MAP"]
    opts["normal_strength"] = strengths[0] if strengths else 1.0
    return {k: v for k, v in maps.items() if v}, opts


def number(value):
    """As a .tres needs it: an exported game drops a shader's number written without its point."""
    return repr(float(f"{value:.3g}"))


def write_material(name, maps, opts):
    """tiles/materials/<name>.tres: tile.gdshader with these images."""
    res, params = [], []

    def texture(param, kind):
        if kind in maps:
            res.append(f'[ext_resource type="Texture2D" path="{save_image(maps[kind], name + "_" + kind)}" id="{param}"]')
            params.append(f'shader_parameter/{param} = ExtResource("{param}")')

    shader = "water" if name == "water" else "tile"
    texture("albedo_texture", "base")
    if shader == "tile":
        texture("normal_texture", "normal")
        texture("glow_texture", "emission")
        color = tuple(opts.get("base_color", (1, 1, 1, 1)))[:3]
        depth = max(-2.0, min(2.0, opts.get("normal_strength", 1.0)))
        params += [f"shader_parameter/albedo_color = Color({color[0]:.4g}, {color[1]:.4g}, {color[2]:.4g}, 1)",
                   f"shader_parameter/roughness = {number(opts.get('roughness', 1.0))}",
                   f"shader_parameter/metallic = {number(opts.get('metallic', 0.0))}",
                   f"shader_parameter/normal_depth = {number(depth)}"]
    with open(os.path.join(TILES, "materials", name + ".tres"), "w") as f:
        f.write('[gd_resource type="ShaderMaterial" format=3]\n\n'
                f'[ext_resource type="Shader" path="res://tiles/{shader}.gdshader" id="shader"]\n'
                + "\n".join(res) + '\n\n[resource]\nshader = ExtResource("shader")\n' + "\n".join(params) + "\n")


def material(ref, libraries, done):
    """Writes the material a row of atlas.json names (see the pipeline's README); its file name."""
    name = re.sub(r"[^a-z0-9]+", "_", ref.split(":")[-1].lower())
    if name in done:
        assert done[name] == ref, f"{ref} and {done[name]} are both called {name}"
        return name
    done[name] = ref
    if ":" not in ref:
        maps, opts = from_blend(bpy.data.materials[ref])
    else:
        lib, rest = ref.split(":", 1)
        root = libraries[lib]
        maps, opts = pbr.from_godot(os.path.join(root["path"], rest + ".tres"), root["project"])
    if name in LIGHTER:
        opts.update(base_color=[LIGHTER[name]] * 3, metallic=0.0)
    write_material(name, maps, opts)
    return name


def join(objects, name, scale):
    """One mesh of `objects` as they stand, scaled."""
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.hide_set(False)
        obj.hide_viewport = False
        obj.data = obj.data.copy()
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = obj.data.name = name
    obj.scale = [s * scale for s in obj.scale]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return obj


def export(objects, path):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=False,
                              export_image_format="NONE")


atlas = json.load(open(os.path.join(PIPELINE, "atlas.json")))
done, rows = {}, []
for row in atlas["rows"]:
    rows.append({"name": row["name"], **{part: material(row[part], atlas["libraries"], done) for part in PARTS}})
json.dump({"shapes": atlas["shapes"], "rows": rows}, open(os.path.join(TILES, "rows.json"), "w"), indent="\t")

slots = {part: bpy.data.materials.new(part) for part in PARTS}
blocks = []
for collection in bpy.context.view_layer.layer_collection.children:
    collection.exclude = False
    collection.hide_viewport = False
for shape in atlas["shapes"]:
    objects = [o for o in bpy.data.collections[shape].all_objects if o.type == "MESH"]
    for obj in objects:
        part = next(p for p in PARTS if obj.name.lower().startswith(p.lower()))
        obj.data = obj.data.copy()
        obj.data.materials.clear()
        obj.data.materials.append(slots[part])
    blocks.append(join(objects, shape, CELL))
export(blocks, os.path.join(TILES, "blocks.glb"))
print("TILES", len(blocks), "shapes,", len(rows), "rows,", len(done), "materials")

for name, (file, scale) in TREES.items():
    bpy.ops.wm.open_mainfile(filepath=os.path.join(PIPELINE, "../../Trees", file))
    for part in ("leaves", "wood"):
        mat = next(m for m in bpy.data.materials if m.name == part or (part == "leaves" and m.name == "green"))
        write_material(f"{name}_{part}", *from_blend(mat))
        mat.name = part
    for obj in [o for o in bpy.data.objects if o.type == "MESH"]:
        for mod in list(obj.modifiers):
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.modifier_apply(modifier=mod.name)
    tree = join([o for o in bpy.data.objects if o.type == "MESH"], name, scale)
    low = min(v.co.z for v in tree.data.vertices)
    for v in tree.data.vertices:  # its foot on the floor, where a block has its middle
        v.co.z -= low
    export([tree], os.path.join(TILES, name + ".glb"))
    print("TREE", name)
