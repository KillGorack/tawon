class_name WeaponSettings
extends Resource
## One file per attack in res://Weapons/settings/, fired with the attack button; one is selected at a time.
## Its numbers are robot stats named <stat_prefix>_damage, _energy, _cooldown and _radius, so skills raise
## them like any other stat (Stats.value).

enum Kind { SHOT, RING }  # SHOT: a bolt toward the target. RING: a frost ring around the player

@export var id: StringName  # the skill that teaches it; "" = always there (the plain Shot)
@export var display_name := ""
@export var sort_order := 0  # order the attack switcher goes through
@export var icon: Texture2D  # its square on the bottom bar; empty = its name there
@export var element: StringName  # which Genius skill boosts it ("" = none)
@export var stat_prefix: StringName
@export var kind := Kind.SHOT
@export var damage := 0.0
@export var energy := 0.0    # cost per use; 0 = free
@export var cooldown := 0.25  # seconds between uses
@export var attack_speed_applies := false  # attack speed (Agility) shortens the cooldown
@export var radius := 0.0    # px, RING only
@export var chills := false  # hits slow monsters (Stats chill_slow / chill_seconds)
@export var sound: AudioStream  # played each time it fires; empty for none

const STATS := [&"damage", &"energy", &"cooldown", &"radius"]

func stat(field: StringName) -> StringName:
	return StringName("%s_%s" % [stat_prefix, field])
