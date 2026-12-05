class_name ItemData
extends Resource
## One file per item in res://Items/data/. Sprite sheets are spin sheets: `columns` frames
## per row, one variant per row; `row` picks this item's variant.

@export var id: StringName
@export var display_name := ""
@export var texture: Texture2D
@export var columns := 16
@export var rows := 8
@export var row := 0
@export var sort_order := 0  # position in the HUD, lowest first
@export var currency := false  # coins: counted in the wallet, not given a slot
@export var secret := false  # left out of the wallet until the player has one
@export var life := 0  # life restored when used
@export var energy := 0  # energy restored when used
@export var teleports_home := false  # using it takes the player to their home space
@export var opens_locks := false  # a key: one is spent opening a locked chest (chest.gd)
@export var light_color := Color(0, 0, 0, 0)  # glow on the floor; transparent = no light
@export var sound: AudioStream  # played when it drops out of something, is picked up, used or moved to/from the home chest
@export var sound_many: AudioStream  # instead of `sound` when more than one moves at once; empty = `sound`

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

# Gets a slot in the belt (and can be used with its number key; a key is spent on a locked chest instead)
func is_usable() -> bool:
	return life > 0 or energy > 0 or teleports_home or opens_locks
