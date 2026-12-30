class_name WorldTheme
extends Resource
## The look of one kind of world. Tiles are the 2D game's atlas coordinates (tiles.gd): cubes in column 1, cones in column 22.

@export var display_name := ""
@export var floor_tile := Vector2i(1, 0)
@export var shore_tile := Vector2i(1, 8)      # walkable rim around water
@export var wall_tile := Vector2i(1, 2)
@export var high_wall_tile := Vector2i(1, 9)  # the highest ground
@export var tint := Color.WHITE               # light over the whole world
@export var mist_color := Color("cfbda8")     # past the edge of the map
@export var tree_chance := 0.04
@export var tree_frames := Vector2i(0, 31)    # 0-15 oaks, 16-31 pines, each at its own turn
@export var cone_tile := Tiles.NONE           # standing decoration that blocks
@export var cone_chance := 0.0
@export_range(0.0, 0.1, 0.0001, "or_greater") var barrel_chance := 0.008  # barrels and crates stand against the walls, like the chests
@export_range(0.0, 0.1, 0.0001, "or_greater") var crate_chance := 0.008
@export_range(0.0, 0.1, 0.0001, "or_greater") var lamp_chance := 0.004    # lamp posts, anywhere like the trees; they shine brighter the darker the layout
@export var ambience: AudioStream             # quiet looping sound while in this world
@export var card_tint := Color(0.69, 0.44, 0.125)  # a Depth Map's card frame in this theme (map_card.gd; bronze)
