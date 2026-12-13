class_name BuffSettings
extends Resource
## One file per ability (buffs, Dash) in res://Buffs/settings/, cast with its key once learned
## (an innate one from the start).
## Its numbers are robot stats named <stat_prefix>_seconds, _energy, _cooldown, _distance and _damage,
## so skills raise them like any other stat (Stats.value).
## Dash and other innate ones have a key each; the others share one key for the selected buff.

@export var id: StringName  # the skill that teaches it
@export var innate := false  # known from the start, no skill needed
@export var display_name := ""
@export var sort_order := 0
@export var icon: Texture2D  # its square on the bottom bar; empty = its name there
@export var key := KEY_E
@export var sound: AudioStream  # played each time it is cast; empty for none
@export var element: StringName  # which Genius skill boosts it ("" = none)
@export var stat_prefix: StringName
@export var seconds := 0.0   # how long it lasts
@export var energy := 0.0    # cost
@export var cooldown := 0.0  # seconds before it can be cast again
@export var distance := 0.0  # px moved (Dash)
@export var reduction_per_level := 0.0  # share of damage taken away while it lasts, per skill level (Frost Aegis, Riposte)
@export var damage := 0.0    # lightning arced back at each attacker while it lasts (Riposte)

const STATS := [&"seconds", &"energy", &"cooldown", &"distance", &"damage"]

func stat(field: StringName) -> StringName:
	return StringName("%s_%s" % [stat_prefix, field])
