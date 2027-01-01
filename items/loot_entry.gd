class_name LootEntry
extends Resource
## One line of a loot table: this item drops with `chance` (0..1), between min and max of it.
## Depth can shape the chance: none before the item's own min_depth, growing to the full chance at full_depth,
## (and none before the item's after_quest is finished), then (with a fade_depth) shrinking to late_share of it by fade_depth.

@export var item: ItemData
@export_range(0.0, 1.0, 0.0001) var chance := 1.0
@export var min_amount := 1
@export var max_amount := 1
@export var full_depth := 1
@export var fade_depth := 0     # 0 = never fades
@export var late_share := 1.0   # of the chance left from fade_depth on

func chance_at(depth: int) -> float:
	var first_depth := item.min_depth
	if depth < first_depth or (item.after_quest != "" and not Quests.is_finished(item.after_quest)):
		return 0.0
	var share := 1.0
	if full_depth > first_depth:
		share = clampf(float(depth - first_depth + 1) / (full_depth - first_depth + 1), 0.0, 1.0)
	if fade_depth > full_depth:
		share *= lerpf(1.0, late_share, clampf(float(depth - full_depth) / (fade_depth - full_depth), 0.0, 1.0))
	return chance * share
