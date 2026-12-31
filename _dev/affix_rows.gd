extends SceneTree
## Prints every prefix, suffix and Bespoke stat as one line of JSON, for ~/dev/godot/_publish_workflows/push_affixes.py:
## the lowest and highest roll, and the item level that first reaches the highest. The numbers come from the game's own
## files and rolling code (AffixData.grown).

func _initialize() -> void:
	await process_frame  # Inventory has loaded the items and affixes by then
	var inventory := root.get_node("Inventory")
	var affixes: Array = inventory._affixes.values()
	affixes.sort_custom(func(a, b): return _stat(a).nocasecmp_to(_stat(b)) < 0)
	var rows := []
	for line: String in ["prefix", "suffix"]:
		for affix: AffixData in affixes:
			if not affix.inherent_only and affix.get(line) != "":
				rows.append(_row(affix, line, inventory.BESPOKE_BOOST))
	for part in inventory._items.values().filter(func(item): return "inherents" in item):  # the body parts
		for affix: AffixData in part.inherents:  # the same at every item level
			rows.append({kind = "Bespoke", name = part.display_name, stat = _stat(affix),
				min_roll = _size(affix, snappedf(part.inherent_min, affix.step)),
				max_roll = _size(affix, snappedf(part.inherent_max, affix.step))})
	print("ROWS:", JSON.stringify(rows))
	quit()

func _row(affix: AffixData, line: String, boost: float) -> Dictionary:
	var low: float = affix.get(line + "_min")
	var high: float = affix.get(line + "_max")
	if absf(low) > absf(high):  # one that lowers its stat: -20% is the high roll
		var swap := low
		low = high
		high = swap
	var stat := _stat(affix)
	if affix.jewellery_cap > 0.0:
		stat += " (jewellery: %d)" % roundi(affix.jewellery_cap)
	return {kind = line.capitalize(), name = affix.get(line), stat = stat, min_roll = _size(affix, affix.grown(low, 1)),
		max_roll = _size(affix, affix.grown(high, affix.max_level)), max_level = _level_of_top(affix, high, 1.0),
		bespoke_max = _size(affix, affix.grown(high, affix.max_level, boost)), bespoke_level = _level_of_top(affix, high, boost)}

# The first item level whose best roll is as good as it gets
func _level_of_top(affix: AffixData, high: float, boost: float) -> int:
	var top := affix.grown(high, affix.max_level, boost)
	var level := 1
	while not is_equal_approx(affix.grown(high, level, boost), top):
		level += 1
	return level

# "attack speed (%)"
func _stat(affix: AffixData) -> String:
	return affix.label.trim_prefix("%").strip_edges() + (" (%)" if affix.percent or affix.label.begins_with("%") else "")

# As the game writes it: 0.1 of a percent affix is 10
func _size(affix: AffixData, value: float) -> float:
	return snappedf(value * 100 if affix.percent else value, 0.01)
