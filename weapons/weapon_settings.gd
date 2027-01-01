class_name WeaponSettings
extends Resource
## One file per attack in res://weapons/settings/, fired with the attack button; one is selected at a time.
## Its numbers are robot stats named <stat_prefix>_damage, _energy, _cooldown and _radius, so skills raise
## them like any other stat (Stats.value).

enum Kind { SHOT, RING, STRIKE, FORK, NAPALM, METEOR, CHARGE }  # SHOT: a bolt toward the target. RING: a frost ring around the player.
# STRIKE: a bolt from the sky onto the monster clicked, if it is within `radius` of the player.
# FORK: an arc to the monster clicked that splits in two at each monster hit, `jumps` times in all.
# NAPALM: a fire bolt toward the target that bursts into a ring of fire `radius` wide on the first monster it hits.
# METEOR: a molten rock falls from the sky onto the monster clicked, if it is within `radius` of the player (as STRIKE,
# but it takes a moment to fall)
# CHARGE: charged up by kills, then everything around the player at once (ChargeSettings).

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
@export var radius := 0.0    # px: RING, how far the ring grows; STRIKE, FORK and METEOR, how far it reaches; NAPALM, its burst's
@export var max_radius := 0.0  # px: `radius` never grows past this with skills and gear; 0 = no limit
@export_range(0.0, 1.0, 0.05) var added_share := 1.0  # how much of the parts' added elemental damage each hit gets: less for a fast attack
@export var jumps := 0       # FORK only: how many more monsters the arc can split to
@export var max_jumps := 0   # the most `jumps` grows to; 0 = no limit
@export var blows := 1.0     # CHARGE only: how many blows' damage it does at once
@export var chills := false  # hits slow monsters (Stats chill_slow / chill_seconds)
@export var pierces := false  # SHOT: flies on through monsters, hitting each it passes once
@export var sound: AudioStream  # played each time it fires (METEOR: as it lands, NAPALM: as it bursts); empty for none

const STATS := [&"damage", &"energy", &"cooldown", &"radius", &"jumps", &"blows"]

func stat(field: StringName) -> StringName:
	return StringName("%s_%s" % [stat_prefix, field])
