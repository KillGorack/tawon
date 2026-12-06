extends Control

signal play_pressed(world_seed: int)
signal item_used(item: ItemData)
signal skills_closed
signal reset_skills_pressed
signal ability_pressed(index: int)
signal attack_cycled(step: int)
signal stash_close_pressed
signal death_dismissed

const SKILL_TABS := [&"attributes", &"core", &"frost", &"fire", &"lightning"]
const TAB_TITLES := {&"attributes": "Attributes", &"core": "Passive", &"frost": "Frost", &"fire": "Fire", &"lightning": "Lightning"}
const TAB_COLORS := {&"attributes": Color("cfbda8"), &"core": Color("9f7649"), &"frost": Color(0.55, 0.82, 1.0), &"fire": Color(1.0, 0.5, 0.2), &"lightning": Color(0.75, 0.6, 1.0)}
const FADE_SECONDS := 0.35  # to and from black, between screens
const SLOT_SIZE := Vector2(72, 72)
const BAG_SLOTS := 18    # home chest panel: 6 x 3
const CHEST_SLOTS := 24  # 6 x 4

@onready var menu: Control = $Menu
@onready var hud: Control = $HUD
@onready var wallet: HBoxContainer = %Wallet
@onready var slots: HBoxContainer = %Slots
@onready var minimap: Control = %Minimap

var _slot_items: Array[ItemData] = []

func _ready() -> void:
	%Play.pressed.connect(func(): play_pressed.emit(randi()))
	%Quit.pressed.connect(func(): await fade_out(); get_tree().quit())
	Inventory.changed.connect(_refresh_inventory)
	Inventory.changed.connect(_refresh_stash)
	%StoreAll.pressed.connect(_store_all)
	%CloseStash.pressed.connect(stash_close_pressed.emit)
	Stats.changed.connect(_refresh_level)
	Stats.changed.connect(_refresh_skills)
	%CloseSkills.pressed.connect(skills_closed.emit)
	%AttackPrev.pressed.connect(attack_cycled.emit.bind(-1))
	%AttackNext.pressed.connect(attack_cycled.emit.bind(1))
	%Attack.pressed.connect(attack_cycled.emit.bind(1))
	Inventory.changed.connect(_refresh_skills)  # Reset Token count
	%ResetSkills.pressed.connect(reset_skills_pressed.emit)
	var tabs: TabContainer = %SkillTabs
	for i in SKILL_TABS.size():
		tabs.set_tab_title(i, TAB_TITLES[SKILL_TABS[i]])
	_refresh_level()
	_refresh_inventory()

# The screen goes black (and takes the clicks) / comes back; await them
func fade_out(seconds := FADE_SECONDS) -> void:
	%Fade.show()
	%Fade.mouse_filter = Control.MOUSE_FILTER_STOP
	await create_tween().tween_property(%Fade, "modulate:a", 1.0, seconds).finished

func fade_in(seconds := FADE_SECONDS) -> void:
	%DeathCaption.hide()
	await create_tween().tween_property(%Fade, "modulate:a", 0.0, seconds).finished
	%Fade.hide()

# On the black screen: "You died" and `text`, until a click or a key; await it
func show_death(text: String) -> void:
	%DeathText.text = text
	%DeathCaption.modulate.a = 0.0
	%DeathCaption.show()
	await create_tween().tween_property(%DeathCaption, "modulate:a", 1.0, 0.6).finished
	await death_dismissed

func _input(event: InputEvent) -> void:
	if %DeathCaption.visible and %DeathCaption.modulate.a >= 1.0 and event.is_pressed() and not event.is_echo() \
			and (event is InputEventKey or event is InputEventMouseButton):
		get_viewport().set_input_as_handled()
		death_dismissed.emit()

func show_menu(message: String) -> void:
	%Message.text = message
	menu.show()
	hud.hide()
	%Play.grab_focus()

func show_hud(place: String) -> void:
	menu.hide()
	hud.show()
	hide_stash()
	%Depth.text = place

func _refresh_level() -> void:
	%Level.text = "Level %d" % Stats.level
	var unspent := _unspent_text()
	if unspent != "":
		%Level.text += "  -  %s (K)" % unspent
	%XpBar.max_value = Stats.xp_to_next()
	%XpBar.value = Stats.xp

func set_life(amount: float, max_amount: float) -> void:
	%LifeOrb.set_value(amount, max_amount)

func set_life_now(amount: float, max_amount: float) -> void:  # every frame (life regen): no animation
	%LifeOrb.set_value_now(amount, max_amount)

func set_energy(amount: float, max_amount: float) -> void:
	%EnergyOrb.set_value_now(amount, max_amount)

# The selected attack, between its < > buttons (hidden while only the plain Shot is learned)
func show_attack(name: String, can_cycle: bool) -> void:
	%Attack.text = name
	%AttackPrev.visible = can_cycle
	%AttackNext.visible = can_cycle

# One button per ability ("Q  Frozen Gale"); update_abilities shows the learned ones and their cooldowns
var _ability_labels: Array = []

func set_abilities(labels: Array) -> void:
	_ability_labels = labels
	for i in labels.size():
		var button := Button.new()
		button.custom_minimum_size = Vector2(170, 72)
		button.focus_mode = Control.FOCUS_NONE
		button.visible = false
		button.pressed.connect(ability_pressed.emit.bind(i))
		%Abilities.add_child(button)

# states: [{learned, ready_in_ms, enough_energy}] in the same order as set_abilities
func update_abilities(states: Array) -> void:
	for i in states.size():
		var button: Button = %Abilities.get_child(i)
		var st: Dictionary = states[i]
		button.visible = st.learned
		button.disabled = st.ready_in_ms > 0 or not st.enough_energy
		var label: String = _ability_labels[i]
		button.text = label if st.ready_in_ms <= 0 else "%s  %.1f" % [label.get_slice(" ", 0), st.ready_in_ms / 1000.0]

# Item in slot (0-based), or null
func slot_item(index: int) -> ItemData:
	return _slot_items[index] if index < _slot_items.size() else null

# Coins show in the wallet (icon + count); usable items get a slot each, numbered for keys 1-9
func _refresh_inventory() -> void:
	for child in wallet.get_children():
		child.queue_free()
	for item in Inventory.all_items().filter(func(item): return item.currency and (not item.secret or Inventory.count(item) > 0)):
		var icon := TextureRect.new()
		icon.texture = item.icon()
		icon.custom_minimum_size = Vector2(32, 32)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.tooltip_text = item.display_name
		wallet.add_child(icon)
		var count := Label.new()
		count.text = str(Inventory.count(item))
		count.theme_type_variation = &"HudLabel"
		if not Inventory.can_carry(item):
			count.text += " (full)"
		wallet.add_child(count)
	for child in slots.get_children():
		child.queue_free()
	_slot_items = Inventory.held().filter(func(item): return item.is_usable())
	for i in _slot_items.size():
		var item := _slot_items[i]
		var slot := _item_slot(item, Inventory.count(item), str(i + 1))
		slot.button_mask = MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT  # either click uses it
		slot.pressed.connect(item_used.emit.bind(item))
		slots.add_child(slot)

# One item as a square slot: icon, count bottom-right, optional key top-left. Used by the
# bottom bar and the home chest grids.
func _item_slot(item: ItemData, count: int, key := "") -> Button:
	var slot := Button.new()
	slot.custom_minimum_size = SLOT_SIZE
	slot.focus_mode = Control.FOCUS_NONE
	slot.tooltip_text = item.display_name
	var icon := TextureRect.new()
	icon.texture = item.icon()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	slot.add_child(icon)
	if key != "":
		slot.add_child(_slot_label(key, Control.PRESET_TOP_LEFT))
	slot.add_child(_slot_label("x%d" % count, Control.PRESET_BOTTOM_RIGHT))
	return slot

# Home chest panel: two grids, what is carried and what is in the chest. Click a slot to move
# one to the other side; Shift+click moves all of it.
func show_stash() -> void:
	%Stash.show()
	_refresh_stash()

func hide_stash() -> void:
	%Stash.hide()

func _refresh_stash() -> void:
	if not %Stash.visible:
		return
	_fill_grid(%BagGrid, Inventory.held(), Inventory.count, Inventory.store, BAG_SLOTS)
	var stashed := Inventory.all_items().filter(func(item): return Inventory.stashed(item) > 0)
	_fill_grid(%ChestGrid, stashed, Inventory.stashed, Inventory.take, CHEST_SLOTS)

func _fill_grid(grid: GridContainer, items: Array, count_of: Callable, move: Callable, min_slots: int) -> void:
	for child in grid.get_children():
		child.queue_free()
	for item in items:
		var slot := _item_slot(item, count_of.call(item))
		slot.pressed.connect(func():
			var before: int = count_of.call(item)
			move.call(item, -1 if Input.is_key_pressed(KEY_SHIFT) else 1)
			_play_sounds({item: before - count_of.call(item)}))
		grid.add_child(slot)
	for i in maxi(min_slots - items.size(), 0):  # empty slots, so it reads as a grid
		var empty := Panel.new()
		empty.custom_minimum_size = SLOT_SIZE
		empty.theme_type_variation = &"EmptySlot"
		grid.add_child(empty)

func _store_all() -> void:
	var moves := {}
	for item in Inventory.held():
		moves[item] = Inventory.count(item)
	Inventory.store_all()
	_play_sounds(moves)

# Item sounds for a move to or from the home chest (item -> amount moved)
func _play_sounds(moves: Dictionary) -> void:
	for stream in ItemData.sounds_for(moves):
		var player := AudioStreamPlayer.new()
		player.stream = stream
		player.finished.connect(player.queue_free)
		add_child(player)
		player.play()

func _slot_label(text: String, corner: Control.LayoutPreset) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"SlotLabel"
	label.set_anchors_and_offsets_preset(corner, Control.PRESET_MODE_MINSIZE, 4)
	return label

# Skill window: one tab per element (+ Core); locked tabs say when they open
func skills_open() -> bool:
	return %Skills.visible

func show_skills() -> void:
	%Skills.show()
	_refresh_skills()

func hide_skills() -> void:
	%Skills.hide()

func _refresh_skills() -> void:
	if not %Skills.visible:
		return
	%SkillPoints.text = "Level %d  -  %s" % [Stats.level, _unspent_text() if _unspent_text() != "" else "no points to spend"]
	var tabs: TabContainer = %SkillTabs
	for i in SKILL_TABS.size():
		var tab: StringName = SKILL_TABS[i]
		var page: VBoxContainer = tabs.get_child(i).get_node("List")
		for child in page.get_children():
			child.queue_free()
		if not Stats.tab_unlocked(tab):
			page.add_child(_skill_note("Unlocks at level %d" % Stats.TAB_UNLOCK_LEVEL[tab]))
			continue
		var skills := Stats.skills_in(tab)
		if skills.is_empty():
			page.add_child(_skill_note("Coming soon"))
		for tier in Stats.TIER_LEVEL:
			var in_tier := skills.filter(func(sk): return sk.tier == tier)
			if in_tier.is_empty():
				continue
			if tab not in [&"attributes", &"core"]:  # these have one tier
				page.add_child(_tier_header(tier))
			for skill in in_tier:
				page.add_child(_skill_card(skill, TAB_COLORS[tab]))
	_refresh_attack_info()
	var tokens := Inventory.count(Inventory.get_item(&"reset_token"))
	%ResetSkills.text = "Reset points (%d token%s)" % [tokens, "" if tokens == 1 else "s"]
	%ResetSkills.disabled = tokens == 0 or Stats.spent() == 0
	%ResetSkills.tooltip_text = "Uses one Reset Token: every skill and attribute point comes back"

# The selected attack's numbers with every bonus counted: name on the left, one tile per number
func _refresh_attack_info() -> void:
	for child in %AttackInfo.get_children():
		child.queue_free()
	var w := Stats.selected_weapon()
	var n := Stats.attack_numbers(w)
	var accent: Color = TAB_COLORS.get(w.element, TAB_COLORS[&"core"])
	var card := PanelContainer.new()
	card.theme_type_variation = &"SkillCard"
	var style: StyleBoxFlat = card.get_theme_stylebox("panel", &"SkillCard").duplicate()
	style.border_color = accent
	card.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 32)
	card.add_child(row)
	row.add_child(_stat_tile(w.display_name, "Selected attack"))
	row.get_child(0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_stat_tile(_number(n.damage), "damage"))
	row.add_child(_stat_tile(_number(n.damage / n.cooldown), "damage / s"))
	row.add_child(_stat_tile("%.2f s" % n.cooldown, "cooldown"))
	row.add_child(_stat_tile(_number(n.energy) if n.energy > 0 else "free", "energy"))
	if w.kind == WeaponSettings.Kind.RING:
		row.add_child(_stat_tile("%d px" % roundi(n.radius), "radius"))
	if n.chill > 0:
		row.add_child(_stat_tile("%d%% for %.1f s" % [roundi(n.slow), n.chill], "chill"))
	%AttackInfo.add_child(card)

# A number over its label, e.g. "12.5" over "damage"
func _stat_tile(value: String, label: String) -> VBoxContainer:
	var tile := VBoxContainer.new()
	tile.add_theme_constant_override("separation", 2)
	var top := Label.new()
	top.text = value
	top.theme_type_variation = &"SkillName"
	tile.add_child(top)
	var bottom := Label.new()
	bottom.text = label
	bottom.theme_type_variation = &"SkillText"
	tile.add_child(bottom)
	return tile

# Whole numbers plain, others with one decimal
static func _number(x: float) -> String:
	return ("%d" % roundi(x)) if is_equal_approx(x, roundf(x)) else ("%.1f" % x)

# e.g. "5 attribute points, 1 skill point" (skill points once the Passive tab is open); "" for none
func _unspent_text() -> String:
	var parts := PackedStringArray()
	for pair in [[Stats.attribute_points(), "attribute"], [Stats.points if Stats.tab_unlocked(&"core") else 0, "skill"]]:
		if pair[0] > 0:
			parts.append("%d %s point%s" % [pair[0], pair[1], "" if pair[0] == 1 else "s"])
	return ", ".join(parts)

# "Tier 2", plus "- opens at level 10" until it is open
func _tier_header(tier: int) -> Label:
	var label := Label.new()
	label.text = "Tier %d" % tier
	if Stats.level < Stats.TIER_LEVEL[tier]:
		label.text += "  -  opens at level %d" % Stats.TIER_LEVEL[tier]
		label.modulate = Color(1, 1, 1, 0.6)
	return label

const PIP_SIZE := Vector2(12, 12)

# A card: name and what it does on the left; level pips and now/next values; the + button.
# Cards of a tier that is not open yet are dimmed.
func _skill_card(skill: SkillData, accent: Color) -> PanelContainer:
	var level := Stats.skill_level(skill)
	var card := PanelContainer.new()
	card.theme_type_variation = &"SkillCard"
	var style: StyleBoxFlat = card.get_theme_stylebox("panel", &"SkillCard").duplicate()
	style.border_color = accent
	card.add_theme_stylebox_override("panel", style)
	if not Stats.tier_open(skill):
		card.modulate = Color(1, 1, 1, 0.45)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	card.add_child(row)

	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 2)
	row.add_child(text)
	var name_label := Label.new()
	name_label.text = skill.display_name
	name_label.theme_type_variation = &"SkillName"
	text.add_child(name_label)
	var about := Label.new()
	about.text = skill.description
	about.theme_type_variation = &"SkillText"
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.custom_minimum_size = Vector2(380, 0)
	text.add_child(about)

	var progress := VBoxContainer.new()
	progress.alignment = BoxContainer.ALIGNMENT_CENTER
	progress.add_theme_constant_override("separation", 6)
	row.add_child(progress)
	if skill.max_level == 0:  # attributes have no limit: the points spent, in place of pips
		var spent := Label.new()
		spent.text = "%d point%s spent" % [level, "" if level == 1 else "s"]
		spent.theme_type_variation = &"SkillName"
		progress.add_child(spent)
	else:
		var pips := HBoxContainer.new()
		pips.add_theme_constant_override("separation", 4)
		for p in skill.max_level:
			var pip := ColorRect.new()
			pip.custom_minimum_size = PIP_SIZE
			pip.color = accent if p < level else Color(accent, 0.18)
			pips.add_child(pip)
		progress.add_child(pips)
	var value := Label.new()
	value.theme_type_variation = &"SkillText"
	value.custom_minimum_size = Vector2(250, 0)
	if level == 0:
		value.text = "First point: " + skill.effect_text(1)
	elif skill.max_level == 0 or level < skill.max_level:
		var now := skill.effect_lines(level)
		var next := skill.effect_lines(level + 1)
		for i in now.size():
			now[i] += "   (next %s)" % next[i].get_slice(" ", 0)
		value.text = "\n".join(now)
	else:
		value.text = skill.effect_text(level) + "   (max)"
	progress.add_child(value)

	var plus := Button.new()
	plus.text = "+"
	plus.custom_minimum_size = Vector2(48, 48)
	plus.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	plus.focus_mode = Control.FOCUS_NONE
	plus.disabled = not Stats.can_spend(skill)
	plus.pressed.connect(Stats.spend.bind(skill))
	row.add_child(plus)
	return card

func _skill_note(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label
