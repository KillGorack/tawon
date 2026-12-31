class_name AffixData
extends Resource
## One stat a body part can roll, one file per stat in res://items/affixes/. Rolled as the prefix
## (the main stat: "Robust Weapon Arm") or the suffix (a smaller one: "... of Longevity").
## Values are added to the stat like a skill's: flat, or (percent) as a share, e.g. 0.1 = +10%.
## Energy and cooldown affixes roll negative: they lower the number.
## A roll grows with the part's item level, evenly from its range at level 1 until `max_level`, where
## the top prefix roll reaches `cap` (suffixes grow by the same factor); a Bespoke grade's boost
## comes on top, still stopped at `cap`. With no cap a roll doesn't grow.

@export var stat: StringName   # a key of Stats.BASE, a weapon or ability stat (e.g. wave_damage), or
                               # skills_<tab> / skills_all: levels added to skills (Stats.bonus_levels),
                               # or resist_all: added to every resistance
@export_multiline var notes := ""  # for whoever tunes it: what it does and its units (not shown in game)
@export var label := ""        # how it reads: "max life"; one starting with "%" reads "+5% fire resistance"
@export var percent := false
@export var prefix := ""
@export var suffix := ""       # "of Longevity"; empty = prefix only
@export var prefix_min := 0.0
@export var prefix_max := 0.0
@export var suffix_min := 0.0
@export var suffix_max := 0.0
@export var step := 1.0        # rolls are rounded to this
@export var color := Color(1, 1, 1, 0)  # tints a part with this as its prefix; transparent = no tint
@export var cap := 0.0         # the most one roll can reach (its size: 0.5 caps -0.6 at -0.5); 0 = no cap
@export var max_level := 300   # the item level where rolls reach full size (a top prefix roll = cap)
@export var weight := 1.0      # how often it is picked as a prefix or suffix, against the others' (1 = as often)
@export var jewellery_cap := 0.0  # on a cogpiece or sprocket (PartData.JEWELLERY) one roll stops here instead; 0 = cap
@export var inherent_only := false  # never rolled as a prefix or suffix: only a part's inherent stat

func roll(as_prefix: bool, level: int, boost := 1.0) -> float:
	var value := randf_range(prefix_min if as_prefix else suffix_min, prefix_max if as_prefix else suffix_max)
	return grown(value, level, boost)

# A roll at this item level, held to `cap` and rounded to `step`
func grown(value: float, level: int, boost := 1.0) -> float:
	value *= growth(level) * boost
	if cap > 0.0:
		value = clampf(value, -cap, cap)
	return snappedf(value, step)

# How much rolls are multiplied at this item level: 1 at level 1, rising evenly to cap / the top
# prefix roll at max_level, and no further
func growth(level: int) -> float:
	var top := maxf(absf(prefix_min), absf(prefix_max))
	if cap <= 0.0 or top <= 0.0 or max_level <= 1:
		return 1.0
	var t := clampf(float(level - 1) / (max_level - 1), 0.0, 1.0)
	return lerpf(1.0, maxf(cap / top, 1.0), t)

# What it can roll, worst to best: "14 to 35", "8 to 20%", "-12 to -30%"; one number when they are the same
func range_text(low: float, high: float) -> String:
	var ends := [low, high].map(func(value): return String.num(value * 100 if percent else value, 1).trim_suffix(".0"))
	var unit := "%" if percent or label.begins_with("%") else ""
	return (ends[0] if ends[0] == ends[1] else " to ".join(ends)) + unit

# "+24 max life", "+12% attack speed", "-15% Dash cooldown"
func text(value: float) -> String:
	if percent:
		return "%+d%% %s" % [roundi(value * 100), label]
	var number := ("%+d" % roundi(value)) if is_equal_approx(value, roundf(value)) else ("%+.1f" % value)
	return number + ("" if label.begins_with("%") else " ") + label
