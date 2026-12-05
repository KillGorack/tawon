class_name SpiderKind
extends Resource
## One file per special kind of spider in res://Character/spider_kinds/ (a plain spider has none).
## Each spider rolls for a kind when the world is made: every kind has its chance by depth, and what's
## left over is plain. Its numbers multiply the plain spider's (whose health grows with depth, see game.gd).

@export var texture: Texture2D  # its sprite sheet (13 frames x 8 angles); empty = the plain one
@export var tint := Color.WHITE
@export var size := 1.0
@export var health := 1.0
@export var speed := 1.0
@export var xp := 1  # times Stats.XP_SPIDER
@export var loot_rolls := 1  # times its loot table is rolled when it dies
@export var extra_loot: LootTable  # rolled once more when it dies; empty = none
@export var first_depth := 1
@export var first_chance := 0.0  # chance of each spider being this kind, at first_depth
@export var chance_per_depth := 0.0
@export var max_chance := 0.0

func chance_at(depth: int) -> float:
	if depth < first_depth:
		return 0.0
	return minf(first_chance + chance_per_depth * (depth - first_depth), max_chance)
