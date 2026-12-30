class_name DifficultyRamp
extends Resource
## How the monsters get harder with depth (count, health, bite damage, speed), drops richer and kills worth more XP, and what
## dying costs: the one file is res://monsters/difficulty_ramp.tres (tune it
## there). Depth 1 has the first values. Health and damage grow by a fixed amount and then compound by a
## share per depth, to keep up with the player's bonuses stacking. A Depth Map's modifiers multiply on top.

@export_group("Count")
@export var first_monsters := 6
@export var monsters_per_depth := 3
@export var max_monsters := 45

@export_group("Health")
@export var first_health := 3.0  # one shot at depth 1
@export var health_per_depth := 1.5
@export_range(0.0, 0.2, 0.001) var health_growth := 0.02  # times (1 + this) per depth, on top

@export_group("Damage")
@export var first_damage := 25.0  # a bite
@export var damage_per_depth := 0.0
@export_range(0.0, 0.2, 0.001) var damage_growth := 0.02  # times (1 + this) per depth, on top

@export_group("Speed")
@export var speed_per_depth := 0.0  # times their own speed: 1 at depth 1, plus this per depth
@export var max_speed := 1.5  # the most it grows to

@export_group("Drops")
@export var drops_per_depth := 0.0  # times every loot chance: 1 at depth 1, plus this per depth
@export var max_drops := 3.0  # the most it grows to

@export_group("XP")
@export_range(0.0, 0.2, 0.001) var xp_growth := 0.02  # a kill's XP: times (1 + this) per depth, on top of the monster's level

@export_group("Resistances")
@export var resist_penalty_per_depth := 0.5  # taken off every player resistance per depth (0 at depth 1), before the 75% cap; may go below 0
@export var max_resist_penalty := 60.0  # the most it grows to

@export_group("Death")
@export_range(0.0, 1.0, 0.01) var death_xp_loss := 0.1  # of the XP a level takes: lost, but never below the level's start
@export_range(0.0, 1.0, 0.005) var death_gem_break := 0.02  # chance of each gem socketed in a worn part breaking
@export_range(0.0, 1.0, 0.005) var death_gem_break_at_zero := 0.05  # instead, dying with no XP into the level (no XP left to lose)

const FILE := "res://monsters/difficulty_ramp.tres"

# The ramp in use (FILE)
static func current() -> DifficultyRamp:
	return load(FILE)

func monster_count(depth: int) -> int:
	return mini(first_monsters + monsters_per_depth * (depth - 1), max_monsters)

func health(depth: int) -> float:
	return (first_health + health_per_depth * (depth - 1)) * pow(1.0 + health_growth, depth - 1)

func damage(depth: int) -> float:
	return (first_damage + damage_per_depth * (depth - 1)) * pow(1.0 + damage_growth, depth - 1)

func speed(depth: int) -> float:
	return minf(1.0 + speed_per_depth * (depth - 1), max_speed)

func xp(depth: int) -> float:
	return pow(1.0 + xp_growth, depth - 1)

func resist_penalty(depth: int) -> float:
	return minf(resist_penalty_per_depth * (depth - 1), max_resist_penalty)

func drops(depth: int) -> float:
	return minf(1.0 + drops_per_depth * (depth - 1), max_drops)
