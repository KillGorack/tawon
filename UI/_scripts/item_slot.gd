class_name ItemSlot
extends Button
## A slot with an item in it (ui.gd builds the icon and counts). Hovering shows the item's popup:
## its name and, for a body part, which part it is and its rolled stats.

const PART_NAMES := {&"head": "Head", &"core": "Core", &"weapon_arm": "Weapon arm", &"claw_arm": "Claw arm",
	&"left_leg": "Left leg", &"right_leg": "Right leg"}

var item: ItemData
var rolls := {}  # a body part's (Inventory.Stack.rolls)

func _make_custom_tooltip(_for_text: String) -> Object:
	var card := PanelContainer.new()
	var bespoke := Inventory.is_bespoke(rolls)
	card.theme_type_variation = &"ItemTipBespoke" if bespoke else &"ItemTip"
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 4)
	card.add_child(lines)
	var name_line := _line(Inventory.full_name(item, rolls), &"SkillName")
	var tint := Inventory.tint(rolls)
	if tint.a > 0.0:  # the name in the part's colour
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
	for stat in Inventory.roll_lines(rolls):
		lines.add_child(_line(stat, &"Label"))
	if rolls.has("depth"):
		lines.add_child(_line("Item level %d  -  found at depth %d" % [rolls.depth, rolls.depth], &"SkillText"))
	return card

func _line(text: String, style: StringName) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = style
	return label
