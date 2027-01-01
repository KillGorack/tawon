class_name ChargeSettings
extends WeaponSettings
## A charged weapon (Kind.CHARGE), one per element, beside the other attacks in res://weapons/settings/. They share one
## charge, which fills with kills and is kept between worlds (Stats.charge). Full, the attack button lets it go at every
## monster around the player; until then the plain Shot fires instead.
## It hits like `blows` blows of its own, the parts' added damage included, all of it in its element. Gems in the arms turn
## shares of that into theirs, as they do for attacks, and each share brings that element's effect with it: a 15% share of
## EMP stuns for 15% as long.

@export_group("Effect")
@export var stun_seconds := 0.0   # can't move or attack; a boss for Monster.LEAST_SHOCK of it
@export var slow_percent := 0.0   # of its speed (Stats.MAX_CHILL_SLOW at most)
@export var slow_seconds := 0.0
@export var burn_share := 0.0     # of its damage done once more, over burn_seconds
@export var burn_seconds := 0.0
