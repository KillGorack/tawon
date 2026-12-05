class_name BuffSettings
extends Resource
## One file per buff in res://Buffs/settings/, cast with its key once learned.
## Its numbers are robot stats named <stat_prefix>_seconds, _energy and _cooldown, so skills raise
## them like any other stat (Stats.value).

@export var id: StringName  # the skill that teaches it
@export var display_name := ""
@export var sort_order := 0
@export var key := KEY_E
@export var element: StringName  # which Genius skill boosts it ("" = none)
@export var stat_prefix: StringName
@export var seconds := 0.0   # how long it lasts
@export var energy := 0.0    # cost
@export var cooldown := 0.0  # seconds before it can be cast again

const STATS := [&"seconds", &"energy", &"cooldown"]

func stat(field: StringName) -> StringName:
	return StringName("%s_%s" % [stat_prefix, field])
