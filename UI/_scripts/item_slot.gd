class_name ItemSlot
extends Button
## A slot with an item in it (ui.gd builds the icon and counts). Hovering shows the item's popup:
## its name and, for a body part, its icon, which part it is and its rolled stats.

const PART_NAMES := {&"head": "Head", &"core": "Core", &"weapon_arm": "Weapon arm", &"claw_arm": "Claw arm",
	&"left_leg": "Left leg", &"right_leg": "Right leg", &"cogpiece": "Cogpiece", &"sprocket": "Sprocket"}

const GEM_PLACES := {"arms": "In an arm", "legs": "In a leg", "head": "In the head", "core": "In the core"}
const ICON_SIZE := Vector2(96, 96)  # a body part's icon on its popup

static var selling := false  # the shop is open: popups say what it pays
var where := &""  # where the item is (Inventory places), for its sell price; "" = not the player's (a shop offer)
var key: Variant = null
var item: ItemData
var rolls := {}  # a body part's (Inventory.Stack.rolls)

func _make_custom_tooltip(_for_text: String) -> Object:
	return make_card()

# Its popup card; with_picture false: lines only, no body part's icon or Depth Map's card (beside its slot in Scratch)
func make_card(with_picture := true) -> Control:
	if item.opens_map and with_picture:  # a Depth Map: its card
		return MapCard.make(rolls)
	var card := PanelContainer.new()
	var bespoke := Inventory.is_bespoke(rolls)
	card.theme_type_variation = &"ItemTipBespoke" if bespoke else &"ItemTip"
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 4)
	if item is PartData and with_picture:  # a body part's icon on the left, its lines beside it
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		var frame := Panel.new()  # framed like an empty slot
		frame.theme_type_variation = &"EmptySlot"
		frame.custom_minimum_size = ICON_SIZE
		frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var picture := TextureRect.new()
		picture.texture = item.icon()
		picture.material = PartData.tint_material(Inventory.tint(rolls), bespoke, Inventory.is_shattered(rolls))
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		picture.set_anchors_preset(Control.PRESET_FULL_RECT)
		frame.add_child(picture)
		row.add_child(frame)
		row.add_child(lines)
		card.add_child(row)
	else:
		card.add_child(lines)
	var name_line := _line(Inventory.full_name(item, rolls), &"SkillName")
	var tint := Inventory.prefix_color(rolls)
	if tint.a > 0.0:  # the name in its prefix's colour, however it is painted
		name_line.add_theme_color_override("font_color", tint.lerp(Color.WHITE, 0.25))
	lines.add_child(name_line)
	if item is PartData:
		var part: String = PART_NAMES[StringName(item.part)]
		if rolls.has("grade"):
			part = "%s %s" % [Inventory.GRADES[rolls.grade], part.to_lower()]
		var part_line := _line(part, &"SkillText")
		if bespoke:
			part_line.add_theme_color_override("font_color", PartData.BESPOKE_GOLD)
		lines.add_child(part_line)
	if item.about != "":
		lines.add_child(_line(item.about, &"SkillText"))
	if item is GemData:  # what it does socketed in each kind of part
		for kind in ["arms", "legs", "head", "core"]:
			var stat: StringName = item.get(kind + "_stat")
			var does := Inventory.gem_bonus_text([stat, item.get(kind + "_value")]) if stat != &"" else "nothing"
			lines.add_child(_line("%s: %s" % [GEM_PLACES[kind], does], &"SkillText" if stat == &"" else &"Label"))
	if rolls.has("depth"):  # a Depth Map: its depth, then its modifiers (as stat lines)
		lines.add_child(_line("Depth %d" % rolls.depth, &"Label"))
	if rolls.has("unknown"):  # No Returns' offers
		lines.add_child(_line("Any grade. You see it once it's yours.", &"Label"))
	elif Inventory.is_shattered(rolls):
		lines.add_child(_line("Shattered: no stats", &"Label"))
	var stats := Inventory.roll_lines(rolls)
	for i in stats.size():
		var stat_line := _line(stats[i], &"Label")
		if rolls.has("inherent") and i == stats.size() - 1:  # the inherent stat, last, in gold
			stat_line.add_theme_color_override("font_color", PartData.BESPOKE_GOLD)
		lines.add_child(stat_line)
	if item is PartData and PartData.SOCKETS.has(item.part) and not Inventory.is_shattered(rolls):
		var names := Inventory.gems(rolls).map(func(id): return Inventory.get_item(id).display_name)
		names.resize(PartData.SOCKETS[item.part])
		lines.add_child(_line("Sockets: " + ", ".join(names.map(func(n): return n if n else "empty")), &"SkillText"))
		var totals := {}  # stat -> amount: what its gems add, the same gem's summed
		for bonus in Inventory.gem_bonuses(item as PartData, rolls):
			totals[bonus[0]] = totals.get(bonus[0], 0.0) + bonus[1]
		for stat in totals:
			lines.add_child(_line(Inventory.gem_bonus_text([stat, totals[stat]]), &"Label"))
	if rolls.has("level"):
		lines.add_child(_line("Item level %d" % rolls.level, &"SkillText"))
	if selling and where != &"":
		var price := Inventory.sell_price_at(where, key)
		lines.add_child(_line(("Sells for %d coin%s" % [price, "" if price == 1 else "s"]) if price > 0 else "The shop won't buy this", &"SkillText"))
	return card

func _line(line_text: String, style: StringName) -> Label:
	var label := Label.new()
	label.text = line_text
	label.theme_type_variation = style
	return label
