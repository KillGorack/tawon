class_name WorldTheme
extends Resource
## The look of one kind of world. Tiles are atlas coords in standard_builder.tres (cubes in
## column 1, cones in column 22). Worlds cycle through the themes by depth.

@export var display_name := ""
@export var floor_tile := Vector2i(1, 0)
@export var shore_tile := Vector2i(1, 8)      # walkable rim around water
@export var wall_tile := Vector2i(1, 2)
@export var high_wall_tile := Vector2i(1, 9)  # the highest ground
@export var tint := Color.WHITE               # light over the whole world
@export var ambience: AudioStream            # quiet looping sound while in this world
@export var mist_color := Color("cfbda8")     # the clouds past the edge of the map (their lightest shade)
@export var card_tint := Color(0.69, 0.44, 0.125)  # a Depth Map's card frame in this theme (map_card.gd; bronze)
@export var tree_chance := 0.04
@export var tree_frames := Vector2i(0, 31)    # which frames of the tree sheet (0-15 oaks, 16-31 pines)
@export var cone_tile := Vector2i(-1, -1)     # standing decoration that blocks; (-1, -1) for none
@export var cone_chance := 0.0
