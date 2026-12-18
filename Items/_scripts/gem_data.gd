class_name GemData
extends ItemData
## A gem: coin-like loot that can be socketed in a body part (Inventory.socket). What it does depends on
## the kind of part it sits in: one stat and amount per kind, added like a part's rolled stats (an empty
## stat: nothing there). Stats are those in Stats.BASE (percent or flat as their affix file says), plus
## convert_<element> (arms: that share of each hit turned into the element) and skill_<skill id>
## (levels added to that one skill).

@export_group("Arms")
@export var arms_stat: StringName
@export var arms_value := 0.0
@export_group("Legs")
@export var legs_stat: StringName
@export var legs_value := 0.0
@export_group("Head")
@export var head_stat: StringName
@export var head_value := 0.0
@export_group("Core")
@export var core_stat: StringName
@export var core_value := 0.0

const KINDS := {"weapon_arm": "arms", "claw_arm": "arms", "left_leg": "legs", "right_leg": "legs", "head": "head", "core": "core"}

func _init() -> void:
	socketable = true

# [stat, amount] it adds socketed in this part (PartData.part); [] for nothing
func bonus_in(part: String) -> Array:
	var kind: String = KINDS.get(part, "")
	if kind == "" or get(kind + "_stat") == &"":
		return []
	return [get(kind + "_stat"), get(kind + "_value")]
