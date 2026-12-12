class_name AffixData
extends Resource
## One stat a body part can roll, one file per stat in res://Items/affixes/. Rolled as the prefix
## (the main stat: "Robust Weapon Arm") or the suffix (a smaller one: "... of Longevity").
## Values are added to the stat like a skill's: flat, or (percent) as a share, e.g. 0.1 = +10%.
## Energy and cooldown affixes roll negative: they lower the number.
## A roll grows with the part's item level: x(1 + LEVEL_GROWTH per level past 1), and with its
## grade (boost), up to `cap`.

const LEVEL_GROWTH := 0.03

@export var stat: StringName   # a key of Stats.BASE, a weapon or ability stat (e.g. wave_damage), or
                               # skills_<tab> / skills_all: levels added to skills (Stats.bonus_levels),
                               # or resist_all: added to every resistance
@export_multiline var notes := ""  # for whoever tunes it: what it does and its units (not shown in game)
@export var label := ""        # how it reads: "max life"; one starting with "%" reads "+5% fire resistance"
@export var percent := false
@export var prefix := ""
@export var suffix := ""       # "of Longevity"
@export var prefix_min := 0.0
@export var prefix_max := 0.0
@export var suffix_min := 0.0
@export var suffix_max := 0.0
@export var step := 1.0        # rolls are rounded to this
@export var color := Color(1, 1, 1, 0)  # tints a part with this as its prefix; transparent = no tint
@export var cap := 0.0         # the most one roll can reach (its size: 0.5 caps -0.6 at -0.5); 0 = no cap
@export var inherent_only := false  # never rolled as a prefix or suffix: only a part's inherent stat

func roll(as_prefix: bool, level: int, boost := 1.0) -> float:
	var value := randf_range(prefix_min, prefix_max) if as_prefix else randf_range(suffix_min, suffix_max)
	value *= (1.0 + LEVEL_GROWTH * (level - 1)) * boost
	if cap > 0.0:
		value = clampf(value, -cap, cap)
	return snappedf(value, step)

# "+24 max life", "+12% attack speed", "-15% Dash cooldown"
func text(value: float) -> String:
	if percent:
		return "%+d%% %s" % [roundi(value * 100), label]
	var number := ("%+d" % roundi(value)) if is_equal_approx(value, roundf(value)) else ("%+.1f" % value)
	return number + ("" if label.begins_with("%") else " ") + label
