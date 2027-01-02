class_name ItemData
extends Resource
## One file per item in res://items/data/. Sprite sheets are spin sheets: `columns` frames
## per row, one variant per row; `row` picks this item's variant.

@export var id: StringName  # saved with the player's things: never change one (the tubes keep their old pearl ones)
@export var display_name := ""
@export_multiline var about := ""  # a line under its name in the hover popup
@export var texture: Texture2D
@export var model: PackedScene  # in the world instead of `texture`: a 3D one, 1 m tall (_dev/export_drops.py); empty = `texture`
@export var ground_texture: Texture2D  # on the floor instead of `texture` (one frame, no spin); empty = `texture`
@export var pile_texture: Texture2D  # several dropped together lie as one pile: a small, a medium and a large one in a row; empty = each lies on its own
@export var columns := 16
@export var rows := 8
@export var row := 0
@export_range(1, 1000) var min_depth := 1  # nothing drops it shallower than this (LootEntry.chance_at)
@export var after_quest := ""  # nor before this quest is finished: its file name in quests/data/, without .tres; empty = no wait
@export var sort_order := 0  # position in the home chest, lowest first
@export var stack_size := 50  # most in one belt or belly slot
@export var currency := false  # coins: money (value), counted as coins found in a world
@export var value := 0  # a coin: what it is worth at the shop
@export var sell_price := 0  # what the home shop pays for one; 0 = it won't buy it (body parts: by grade, ShopData)
@export var life := 0  # life restored when used
@export var energy := 0  # energy restored when used
@export var teleports_home := false  # using it takes the player to their home space
@export var opens_locks := false  # a key: one is spent opening a locked chest (chest.gd)
@export var rerolls_parts := false  # a Reroll Die: one is spent dropped on a body part, rolling its stats anew (Inventory.reroll)
@export var rerolls_grade := false  # with rerolls_parts: the part's grade (Stock/Tuned/Bespoke) is rolled anew too
@export var rerolls_line := ""  # a tube: "prefix", "suffix" or "inherent"; dropped on a body part that has that line of stats, rolls it alone anew (Inventory.reroll)
@export var repairs := false  # borax: dropped on a shattered body part, gives it new stats at its grade and item level (Inventory.reroll)
@export var polishes := false  # chromium: dropped on a body part, moves its weakest stat halfway to its best roll (Inventory.polish)
@export var raises_level := 0  # coal: dropped on a body part, raises its item level by this, its stats growing along (Inventory.heat)
@export var copy_odds := PackedFloat32Array()  # an Echostone: the chances of 1, 2, 3... copies of the item it is dropped on in the belly (Inventory.copy_item); empty = not one
@export var adds_map_mod := false  # dropped on a Depth Map: adds one modifier it lacks (Inventory.modify_map)
@export var socketable := false  # a gem: dropped on a body part, it fills one of its empty sockets (Inventory.socket)
@export var opens_map := false  # a Depth Map: opened at the home Map Table (Inventory.MAP); its depth is in its rolls
@export var beams := false  # on the floor, a gold beam of light up from it, as a Bespoke part's (a very rare find)
@export var glints := false  # on the floor, a bright glint sweeps across it now and then (loot_glint.gdshader)
@export var light_color := Color(0, 0, 0, 0)  # glow on the floor; transparent = no light
@export var sound: AudioStream  # played when it drops out of something, is picked up, used or moved to/from the home chest
@export var sound_many: AudioStream  # instead of `sound` when more than one moves at once; empty = `sound`


const LAYERS := 2 | 4  # a model's: lit by the world's actor lights, but not by the glow it gives off itself, which would wash it out

## Its `model`, `metres` tall
func new_model(metres: float) -> Node3D:
	var look: Node3D = model.instantiate()
	look.scale = Vector3.ONE * metres
	for mesh: MeshInstance3D in look.find_children("*", "MeshInstance3D"):
		mesh.layers = LAYERS
	return look

func sound_for(amount: int) -> AudioStream:
	return sound_many if amount > 1 and sound_many else sound

# The sounds for several items moving at once (item -> amount): one per kind of sound,
# the "many" one when that kind moves more than one in total
static func sounds_for(moves: Dictionary) -> Array[AudioStream]:
	var totals := {}  # sound -> [an item with it, total amount]
	for item: ItemData in moves:
		if item.sound == null or moves[item] <= 0:
			continue
		var entry: Array = totals.get(item.sound, [item, 0])
		entry[1] += moves[item]
		totals[item.sound] = entry
	var list: Array[AudioStream] = []
	for entry in totals.values():
		list.append(entry[0].sound_for(entry[1]))
	return list

func cell_size() -> Vector2:
	return texture.get_size() / Vector2(columns, rows)

# First frame of this item's row, for the HUD
func icon() -> Texture2D:
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = Rect2(Vector2(0, row * cell_size().y), cell_size())
	return atlas

# Each one carries its own rolls (a body part's stats, a map's depth): kept one per slot, not stacked by id
func keeps_rolls() -> bool:
	return opens_map

# Can go on the belt and be used from there (a key: spent from the belt on a locked chest)
func is_usable() -> bool:
	return life > 0 or energy > 0 or teleports_home or opens_locks
