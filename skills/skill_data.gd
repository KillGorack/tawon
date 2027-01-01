class_name SkillData
extends Resource
## One file per skill in res://skills/data/. Each point adds `per_level` to one robot stat:
## as a percent of it (0.08 = +8%) when `percent`, otherwise as a flat amount.
## A skill can raise a second stat the same way (`stat_2` and the fields after it).

@export var id: StringName
@export var display_name := ""
@export_multiline var description := ""  # one line: what it does (shown on its card)
@export var tab: StringName = &"core"  # which tab of the skill window it sits in; "attributes" spends attribute points
@export var tier := 1  # 1-3; tiers open by level (Stats.TIER_LEVEL), the last by depth too (TIER_DEPTH)
@export var sort_order := 0
@export var stat: StringName           # a key of Stats.BASE, or a weapon or buff stat (e.g. wave_damage)
@export var stat_label := ""           # how the stat reads in the window, e.g. "max life"
@export var per_level := 0.05
@export var percent := true
@export var max_level := 10  # 0 = no limit (attributes)
@export var stat_2: StringName         # optional second stat; empty for none
@export var stat_label_2 := ""
@export var per_level_2 := 0.05
@export var percent_2 := true

# What each point raises: [stat, per_level, percent] for one or both stats
func bonuses() -> Array:
	var list := [[stat, per_level, percent]]
	if stat_2 != &"":
		list.append([stat_2, per_level_2, percent_2])
	return list

# One line per stat, e.g. "+24% max life" for 3 points of 8%
func effect_lines(level: int) -> PackedStringArray:
	var lines := PackedStringArray([_effect(stat_label, per_level, percent, level)])
	if stat_2 != &"":
		lines.append(_effect(stat_label_2, per_level_2, percent_2, level))
	return lines

func effect_text(level: int) -> String:
	return "\n".join(effect_lines(level))

# A label starting with "%" reads "+15% slow on hit"
static func _effect(label: String, per: float, is_percent: bool, level: int) -> String:
	var amount := per * level
	if is_percent:
		var pct := amount * 100
		var shown := ("%+d" % roundi(pct)) if is_equal_approx(pct, roundf(pct)) else ("%+.1f" % pct)
		return "%s%% %s" % [shown, label]
	var number := ("%+d" % roundi(amount)) if is_equal_approx(amount, roundf(amount)) else ("%+.1f" % amount)
	return number + ("" if label.begins_with("%") else " ") + label
