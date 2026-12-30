"""Exports the body part drops to items/parts.glb, each posed as it is in Norkelp's part_factory.blend. Never saves the .blend.

Run from the project folder:  blender -b -P _dev/export_parts.py

One mesh per part, named as its slot (head, core, weapon_arm...), its middle on its origin.
"""
import os
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
FACTORY = os.path.expanduser("~/dev/blender/renders/Norkelp/Characters/Grunch/part_factory.blend")
SIZE = 0.8  # metres a part's longest side measures

bpy.ops.wm.open_mainfile(filepath=os.path.realpath(FACTORY))
bpy.data.materials["ABB Orange"].name = "paint"  # what a drop's colour goes on (body.gd)
parts = []
for part in bpy.data.collections["_Parts"].children:
    bpy.ops.object.select_all(action="DESELECT")
    for obj in part.objects:
        obj.hide_set(False)
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
    bpy.context.view_layer.update()
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = obj.data.name = part.name.removesuffix("_base")
    obj.data.transform(obj.matrix_world)
    obj.matrix_world = Matrix()
    low, high = (Vector([pick(v.co[i] for v in obj.data.vertices) for i in range(3)]) for pick in (min, max))
    obj.data.transform(Matrix.Scale(SIZE / max(high - low), 4) @ Matrix.Translation(-(low + high) / 2))
    obj.data.validate()
    parts.append(obj)

bpy.ops.object.select_all(action="DESELECT")
for obj in parts:
    obj.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "../items/parts.glb"), export_format="GLB", use_selection=True,
                          export_animations=False, export_image_format="JPEG")
print("PARTS", [(o.name, [round(d, 2) for d in o.dimensions]) for o in parts])
