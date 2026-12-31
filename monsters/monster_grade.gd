class_name MonsterGrade
extends Resource
## How important a monster is: one file per grade in res://monsters/grades/ (see the roller in
## world.gd). Its numbers multiply the monster's; its name is "<prefix> <skin> <monster> <suffix>",
## each part only when there is one. All name words are picked from Corpora
## (github.com/dariusk/corpora, CC0): prefixes from words/adjs.json, humans/descriptions.json and
## humans/moods.json; the boss's suffixes from archetypes/character.json.

@export var display_name := ""
@export var name_color := Color.WHITE
@export var name_glows := false  # the name pulses
@export var health := 1.0
@export var xp := 1             # times the monster's xp
@export var damage := 1.0     # times a bite's damage
@export var life_steal := 1.0  # share of the player's life steal that works on it
@export var loot_rolls := 1     # times its loot table is rolled when it dies
@export var part_chance := 0.0  # chance of dropping one body part when it dies
@export var item_level_bonus := 0  # a part it drops is this many levels above the depth
@export var procured_chance := 0.0  # chance of dropping a Procured part when it dies (ProcuredData)
@export var size := 1.0
@export var hit_stun := 1.0     # times the monster's hit stun (tougher grades shake hits off sooner)
@export var tint := Color.WHITE
@export var aura_color := Color.WHITE
@export var aura_size := 0.0    # 0 = no aura
@export var skin_chance := 0.0  # chance of it wearing a skin (see MonsterSkin)
@export var prefixes := PackedStringArray()  # not `PackedStringArray = []`: with that default, exporting saves the list empty
@export var suffixes := PackedStringArray()
@export var first_depth := 1
@export var first_chance := 0.0  # chance of each monster being this grade, at first_depth
@export var chance_per_depth := 0.0
@export var max_chance := 0.0

func chance_at(depth: int) -> float:
	if depth < first_depth:
		return 0.0
	return minf(first_chance + chance_per_depth * (depth - first_depth), max_chance)

func roll_name(rng: RandomNumberGenerator, base_name: String) -> String:
	var parts := PackedStringArray()
	if not prefixes.is_empty():
		parts.append(prefixes[rng.randi() % prefixes.size()])
	parts.append(base_name)
	if not suffixes.is_empty():
		parts.append(suffixes[rng.randi() % suffixes.size()])
	return " ".join(parts)
