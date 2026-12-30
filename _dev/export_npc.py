"""Exports the NPC (one mesh on his bones, his animations) to npcs/npc.glb. Never saves the .blend.

Run from the project folder:  blender -b ~/dev/blender/renders/Characters/Sessions/character_organized.blend -P _dev/export_npc.py
"""
import os
import bpy

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../npcs/npc.glb")

rig = bpy.data.objects["Rig"]
parts = [o for o in bpy.data.objects if o.type == "MESH" and o.parent == rig]
rig.data.pose_position = "REST"
bpy.context.view_layer.update()
bpy.ops.object.select_all(action="DESELECT")
for part in parts:  # every piece follows its bone completely
    world, bone = part.matrix_world.copy(), part.parent_bone
    part.hide_set(False)
    part.parent = None
    part.matrix_world = world
    part.vertex_groups.clear()
    part.vertex_groups.new(name=bone).add(range(len(part.data.vertices)), 1.0, "REPLACE")
    part.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.convert(target="MESH")
bpy.ops.object.join()
body = bpy.context.object
body.name = body.data.name = "npc"
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
body.data.validate()
body.parent = rig
body.modifiers.new("rig", "ARMATURE").object = rig
rig.data.pose_position = "POSE"

for action in bpy.data.actions:
    if action.use_cyclic:
        action.name += "-loop"  # Godot loops clips with this ending, and drops it from the name

rig.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=OUT, export_format="GLB", use_selection=True,
    export_def_bones=True,             # leave out the foot controls...
    export_force_sampling=True,        # ...and bake what they do into the real bones
    export_animation_mode="ACTIONS", export_anim_slide_to_zero=True)
