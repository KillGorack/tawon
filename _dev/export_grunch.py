"""Exports Grunch (rig, base parts, animations) to character/grunch.glb. Never saves the .blend.

Run from the project folder:  blender -b _dev/grunch.blend -P _dev/export_grunch.py
"""
import os
import bpy

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../character/grunch.glb")
GUN_ARM = ("hand_ik.L", "arm_pole.L")


def fcurves(action):
    for layer in action.layers:
        for strip in layer.strips:
            for bag in strip.channelbags:
                yield from bag.fcurves


# `shoot`: standing still with the gun up, made of idle's body and run_shoot's gun arm
shoot = bpy.data.actions["idle"].copy()
shoot.name = "shoot"
aimed = {(fc.data_path, fc.array_index): fc.evaluate(1) for fc in fcurves(bpy.data.actions["run_shoot"])}
for fc in fcurves(shoot):
    if any(bone in fc.data_path for bone in GUN_ARM):
        for key in fc.keyframe_points:
            key.co.y = key.handle_left.y = key.handle_right.y = aimed[(fc.data_path, fc.array_index)]

for action in list(bpy.data.actions):
    if action.get("kind") == "pose":  # `display` is for icons, not an animation
        bpy.data.actions.remove(action)
    elif action.use_cyclic:
        # A sprite loop jumps from its last frame to its first. A 3D one blends, so it needs
        # the first frame again at the end.
        first, last = action.frame_range
        for fc in fcurves(action):
            fc.keyframe_points.insert(last + 1, fc.evaluate(first))
        action.frame_end = last + 1
        action.name += "-loop"  # Godot loops clips with this ending, and drops it from the name

bpy.data.materials["ABB Orange"].name = "paint"  # the part a drop recolours

bpy.ops.object.select_all(action="DESELECT")
bpy.data.objects["Rig"].select_set(True)
for part in bpy.data.collections["parts"].children:
    if part.name == part.get("slot", "") + "_base":
        for obj in part.objects:
            obj.select_set(True)
            obj.data.validate()

bpy.ops.export_scene.gltf(
    filepath=OUT, export_format="GLB", use_selection=True,
    export_def_bones=True,             # leave out the IK handles...
    export_force_sampling=True,        # ...and bake what they do into the real bones
    export_animation_mode="ACTIONS", export_anim_slide_to_zero=True)
