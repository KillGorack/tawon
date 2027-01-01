extends Control

signal play_pressed
signal depth_chosen(depth: int)  # the home portal's depth picker
signal slot_used(index: int)
signal skills_closed
signal reset_skills_pressed
signal ability_pressed(index: int)
signal attack_cycled
signal inventory_close_pressed
signal shop_icon_pressed        # the home icons (shown at home only)
signal games_icon_pressed
signal transmuter_icon_pressed
signal map_icon_pressed
signal build_icon_pressed
signal skills_icon_pressed  # shown while points are left to spend
signal map_open_pressed  # the Map Table's Open
signal death_dismissed
signal reward_claimed(quest: QuestData)
signal talk_closed
signal item_dropped(where: StringName, key: Variant)  # one of a slot let go outside the panels: onto the floor

const FIND_PX := 48  # a thing to find, under the minimap and in the talk box
const QUEST_TRACK := preload("res://ui/quest_track.tscn")
const SILHOUETTE := preload("res://ui/shaders/silhouette.gdshader")
const SKILL_TABS := [&"attributes", &"core", &"frost", &"fire", &"lightning"]
const SHIFT_POINTS := 10  # attribute points a Shift+click spends
const TAB_TITLES := {&"attributes": "Attributes", &"core": "Passive", &"frost": "Frost", &"fire": "Fire", &"lightning": "Lightning"}
const TAB_COLORS := {&"attributes": Color("cfbda8"), &"core": Color("9f7649"), &"frost": Color("3fa0ff"), &"fire": Color("ff3b2f"), &"lightning": Color("ffd630")}  # the element colours, as their affixes
const FADE_SECONDS := 0.35  # to and from black, between screens
const SLOT_SIZE := Vector2(72, 72)
const SOCKET_TEXTURE := preload("res://graphics/ui/socket.png")
const SOCKETS_SPAN := 0.8  # of a body part's slot its sockets cover, while hovered
const SOCKET_GEM := 0.7  # of the socket a gem fills (the socket's hole)
const EMPTY_SOCKET_ALPHA := 0.5  # empty sockets, faded
const SHATTER_SOUND := preload("res://items/sounds/shatter.ogg")  # a reroll that broke the part
const BODY_SLOT_SIZE := Vector2(112, 112)  # the body's slots, above the belly
const CREDITS_FILE := "res://ATTRIBUTION.md"  # the one list of credits (exported with the game)
const CHEST_TABS := ["Items", "Parts", "Maps", "Scratch"]
const GAMES_TABS := ["No Returns"]  # the Games panel's; only one game so far
const BLIND_ROLLS := {shattered = true, unknown = true}  # how No Returns shows its parts: grey, "Unidentified"
const ITEMS_TAB := 0
const PARTS_TAB := 1
const MAPS_TAB := 2
const SKIPPED_ALPHA := 0.4  # an item the loot filter skips, faded in its slots
const PROCURED_SLOT_NOISE := 2.5  # a Procured part's slot: its card's noise this much finer
const SCRATCH_TAB := 3  # one part or map worked on with the chest's modifiers (no grid)
var _talk_npc: Npc
var _talk_state := QuestMarker.State.NONE  # what he talks about
var _talk_quests: Array = []  # the quests he still has to talk about, this one first
var _talk_pages: Array[String] = []  # what he still has to say
var _talk_answer := ""  # the button on the last page; empty: none
var _chest_tab := 0
var _chest_tabs: Array[Button] = []
var _blind_last := {}  # No Returns: the part bought last, {id, rolls} as it came (not saved)
const MAP_GROUP := 25  # the Maps tab groups maps by depth, this many depths a group
var _map_group := 0  # the Maps tab's group shown: 0 all, n depths (n-1)*MAP_GROUP+1 .. n*MAP_GROUP
const CHEST_SLOTS := 24  # shown at least, 6 x 4 (one per kind of item; it grows past that)

@onready var menu: Control = $Menu
@onready var hud: Control = $HUD
@onready var slots: HBoxContainer = %Slots
@onready var minimap: Control = %Minimap

func _ready() -> void:
	%Quit.pressed.connect(func(): await fade_out(); get_tree().quit())
	for pair in [[%Play, %CharactersCard], [%Settings, %SettingsCard], [%CreditsButton, %Credits]]:
		pair[0].toggled.connect(_show_card.bind(pair[0], pair[1]))
	Inventory.changed.connect(_refresh_inventory)
	%MapDetails.custom_minimum_size = MapCard.SIZE  # room for the card from the start: the panels don't jump when a map is put down
	Inventory.changed.connect(_refresh_shop)
	Inventory.changed.connect(_refresh_games)
	%StoreAll.pressed.connect(func(): _play_sounds(Inventory.store_all()))
	%Organize.pressed.connect(Inventory.organize)
	_chest_tabs = _build_tabs(%ChestCorner, CHEST_TABS.size(), func(i):
		_chest_tab = i
		_refresh_inventory())
	for tab in _build_tabs(%GamesCorner, GAMES_TABS.size(), func(_i): pass):
		tab.text = GAMES_TABS[tab.get_index()]
		tab.button_pressed = tab.get_index() == 0
	var grid: GridContainer = %ChestGrid  # Scratch (no grid) as wide as the chest's grid and its scroll bar: the panel keeps its size
	%Scratch.custom_minimum_size.x = grid.columns * SLOT_SIZE.x + (grid.columns - 1) * grid.get_theme_constant("h_separation") \
		+ %ChestScroll.get_v_scroll_bar().get_combined_minimum_size().x
	%Transmute.pressed.connect(func():
		var recipe := Inventory.transmute()
		if recipe and recipe.output:
			_play_sounds({recipe.output: recipe.output_count})
		elif recipe:  # a part's gems destroyed
			_play_stream(SHATTER_SOUND))
	%ShopIcon.pressed.connect(shop_icon_pressed.emit)
	%GamesIcon.pressed.connect(games_icon_pressed.emit)
	%BuildIcon.pressed.connect(build_icon_pressed.emit)
	%TransmuterIcon.pressed.connect(transmuter_icon_pressed.emit)
	%MapIcon.pressed.connect(map_icon_pressed.emit)
	%OpenMap.pressed.connect(map_open_pressed.emit)
	%CloseInventory.pressed.connect(inventory_close_pressed.emit)
	%Shop.set_drag_forwarding(Callable(), _can_stage, _stage)  # an item dropped anywhere on the shop goes into its cells
	%SellAll.pressed.connect(func():
		var sounds := {}
		for i in Inventory.SELLING_SLOTS:
			var item := Inventory.item_in(Inventory.SELLING, i)
			if item:
				sounds[item] = 1
		if Inventory.sell_all() > 0:
			_play_sounds(sounds))
	%DestroyKeep.pressed.connect(%DestroyConfirm.hide)
	%DepthStay.pressed.connect(hide_depth_picker)
	%TalkClose.pressed.connect(hide_talk)
	%TalkYes.pressed.connect(_answer)
	Quests.changed.connect(_refresh_quests)
	%DepthGo.pressed.connect(_choose_depth)
	%DepthSpin.get_line_edit().text_submitted.connect(func(_t): _choose_depth())
	%DestroyYes.pressed.connect(func():
		%DestroyConfirm.hide()
		if _to_destroy.has("first"):  # a group of maps
			Inventory.destroy_maps(_to_destroy.first, _to_destroy.last)
		else:
			Inventory.destroy(_to_destroy.where, _to_destroy.key))
	%DestroyMaps.pressed.connect(_ask_destroy_maps)
	%MapGroups.item_selected.connect(func(index: int):
		_map_group = %MapGroups.get_item_id(index)
		_refresh_inventory())
	Stats.changed.connect(_refresh_level)
	Controls.changed.connect(_show_keys)
	Stats.changed.connect(_refresh_stats)
	Stats.changed.connect(_refresh_skills)
	%CloseSkills.pressed.connect(skills_closed.emit)
	%SkillsIcon.pressed.connect(skills_icon_pressed.emit)
	%Attack.pressed.connect(attack_cycled.emit)
	Inventory.changed.connect(_refresh_skills)  # Reset Token count
	%ResetSkills.pressed.connect(reset_skills_pressed.emit)
	var tabs: TabContainer = %SkillTabs
	for i in SKILL_TABS.size():
		tabs.set_tab_title(i, TAB_TITLES[SKILL_TABS[i]])
	_refresh_level()
	_refresh_quests()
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
	if _rebinding != &"" and event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		if event.keycode in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]:  # held for a combination: wait for its key
			return
		Controls.rebind(_rebinding, event.get_keycode_with_modifiers())
		_rebinding = &""
		_build_controls()
		return
	if %DeathCaption.visible and %DeathCaption.modulate.a >= 1.0 and event.is_pressed() and not event.is_echo() \
			and (event is InputEventKey or event is InputEventMouseButton):
		get_viewport().set_input_as_handled()
		death_dismissed.emit()

# The main menu's buttons each open their card on the right, one at a time
func _show_card(on: bool, button: Button, card: Control) -> void:
	card.visible = on
	if not on:
		return
	for other in [%Play, %Settings, %CreditsButton]:
		if other != button:
			other.button_pressed = false
	if card == %CharactersCard:
		_build_characters()
	elif card == %SettingsCard:
		_build_controls()
	elif %CreditsList.get_child_count() == 0:
		_build_credits()

const MAP_ICON_SHADER := preload("res://ui/shaders/map_icon.gdshader")
const ROBOT_PREVIEW := preload("res://ui/robot_preview.tscn")  # the big robot on the characters card

const ROW_HEIGHT := 56.0  # the characters card's rows and buttons
const ROW_GAP := 8  # between every row, button and column of the card
const ROW_WIDTH := 360.0  # a character's button, without its X
const ELEMENT_ICON := 20.0  # a build's element icons: on its row, ELEMENT_ICON_BIG in the robot's window
const ELEMENT_ICON_BIG := 28.0
const ROW_PAD := 12  # inside a row, before its icons and between icons and name
const SLOT_RIM := 3  # px of dark rim outside the bronze edge in Graphics/ui/slot.png

# Characters card: the list on the left (pick one; X deletes it, after asking), New Character at its foot;
# the chosen robot big on the right, its parts tinted as in the game, and Play under it
func _build_characters() -> void:
	for child in %CharactersBox.get_children():
		child.queue_free()
	%CharactersBox.add_theme_constant_override("separation", ROW_GAP)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", ROW_GAP)
	%CharactersBox.add_child(left)
	var group := ButtonGroup.new()
	for id in Characters.ids():
		var info := Characters.info(id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", ROW_GAP)
		left.add_child(row)
		var pick := Button.new()
		pick.toggle_mode = true
		pick.button_group = group
		pick.button_pressed = id == Characters.current
		pick.custom_minimum_size = Vector2(ROW_WIDTH, ROW_HEIGHT)
		pick.focus_mode = Control.FOCUS_NONE
		var inside := HBoxContainer.new()  # room for all three element icons, so every name starts in line
		inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inside.add_theme_constant_override("separation", ROW_PAD)
		inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inside.offset_left = ROW_PAD
		pick.add_child(inside)
		var icons := _element_icons(info.elements, ELEMENT_ICON)
		icons.custom_minimum_size.x = 3 * ELEMENT_ICON + 2 * 4
		inside.add_child(icons)
		var label := Label.new()
		label.text = "%s:  level %d, depth %d" % [info.name, info.level, info.depth]
		inside.add_child(label)
		pick.pressed.connect(func():
			Characters.use(id)
			_build_characters())
		row.add_child(pick)
		var x := Button.new()
		x.text = "X"
		x.custom_minimum_size = Vector2(ROW_HEIGHT, ROW_HEIGHT)
		x.focus_mode = Control.FOCUS_NONE
		x.tooltip_text = "Delete %s" % info.name
		x.pressed.connect(_ask_delete.bind(id, info.name))
		row.add_child(x)
	var add := Button.new()
	add.text = "New Character"
	add.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END  # at the bottom, level with Play (no spacer: it added a gap when full)
	add.custom_minimum_size = Vector2(ROW_WIDTH + ROW_GAP + ROW_HEIGHT, ROW_HEIGHT)
	add.focus_mode = Control.FOCUS_NONE
	add.disabled = Characters.ids().size() >= Characters.MAX
	add.tooltip_text = "Full: %d characters at most" % Characters.MAX if add.disabled else ""
	add.pressed.connect(_ask_name)
	left.add_child(add)

	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", ROW_GAP)
	%CharactersBox.add_child(right)
	var stage := Panel.new()  # the robot's window: the item slot's frame, big
	stage.theme_type_variation = &"EmptySlot"
	var side := Characters.MAX * ROW_HEIGHT + (Characters.MAX - 1) * ROW_GAP  # as tall as a full list: Play lines up with New Character
	stage.custom_minimum_size = Vector2(side, side)
	stage.clip_contents = true
	right.add_child(stage)
	var frame: StyleBoxTexture = stage.get_theme_stylebox("panel").duplicate()
	frame.set_expand_margin_all(SLOT_RIM)  # the slot art's dark rim goes outside, so its bronze edge lines up with the buttons'
	stage.add_theme_stylebox_override("panel", frame)
	if Characters.current != "":
		stage.add_child(ROBOT_PREVIEW.instantiate())
		var rename := Button.new()  # quiet text, floating in the window's top-right corner
		rename.text = "Rename"
		rename.flat = true
		rename.focus_mode = Control.FOCUS_NONE
		rename.add_theme_font_size_override("font_size", 16)
		rename.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
		rename.pressed.connect(func():
			_menu_popup("Rename %s" % Stats.player_name, "Rename", func(new_name):
				Stats.rename(new_name)
				_build_characters(), true, Stats.player_name))
		stage.add_child(rename)
		var build := _element_icons(Characters.info(Characters.current).elements, ELEMENT_ICON_BIG)
		build.position = Vector2(ROW_PAD, ROW_PAD)  # top-left corner, opposite Rename
		stage.add_child(build)
	var play := Button.new()
	play.text = "Play"
	play.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	play.disabled = Characters.current == ""
	play.pressed.connect(play_pressed.emit)
	right.add_child(play)

# A build's element icons in a row (Characters.ELEMENTS), each `size` px, named in its tooltip
func _element_icons(elements: Array, icon_size: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	row.add_theme_constant_override("separation", 4)
	for element in elements:
		var icon := TextureRect.new()
		icon.texture = load("res://graphics/icons/ui/element_%s.svg" % element)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(icon_size, icon_size)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon)
	return row

# The small popup over the menu: `text`, an optional name field, and two buttons; `on_yes` gets the field's text
func _menu_popup(text: String, yes: String, on_yes: Callable, with_field := false, field_text := "") -> void:
	for child in %PopupRows.get_children():
		child.queue_free()
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 336
	%PopupRows.add_child(label)
	var field := LineEdit.new()
	if with_field:
		field.max_length = 20
		field.custom_minimum_size = Vector2(336, 48)
		field.placeholder_text = "Name"
		field.text = field_text
		%PopupRows.add_child(field)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 16)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	%PopupRows.add_child(buttons)
	var no := Button.new()
	no.text = "Cancel"
	no.custom_minimum_size = Vector2(160, 48)
	no.focus_mode = Control.FOCUS_NONE
	no.pressed.connect(%MenuPopup.hide)
	buttons.add_child(no)
	var ok := Button.new()
	ok.text = yes
	ok.custom_minimum_size = Vector2(160, 48)
	ok.focus_mode = Control.FOCUS_NONE
	var go := func(_t = ""):
		if ok.disabled:
			return
		%MenuPopup.hide()
		on_yes.call(field.text.strip_edges())
	ok.pressed.connect(go)
	buttons.add_child(ok)
	if with_field:
		ok.disabled = field_text == ""
		field.text_changed.connect(func(t): ok.disabled = t.strip_edges() == "")
		field.text_submitted.connect(go)
	%MenuPopup.show()
	if with_field:
		field.grab_focus()
		field.select_all()

func _ask_name() -> void:
	_menu_popup("New character", "Create", func(player_name):
		Characters.create(player_name)
		_build_characters(), true)

func _ask_delete(id: String, player_name: String) -> void:
	_menu_popup("Delete %s for good? Their level, skills, belt, inventory and body parts are lost.\nThe home chest is shared and stays." % player_name,
		"Delete", func(_t):
			Characters.delete(id)
			_build_characters())

func show_menu(message: String) -> void:
	%Message.text = message
	menu.show()
	hud.hide()
	if %CharactersCard.visible:  # still open from before playing: show the robot as it is now
		_build_characters()
	%Play.grab_focus()

# place_name and depth go in the minimap's top corners ("Ruins", "Depth 30"); home has no depth
func show_hud(place_name: String, depth := "") -> void:
	menu.hide()
	hud.show()
	hide_inventory()
	%PlaceName.text = place_name
	%PlaceDepth.text = depth
	_show_map_mods()

# The block at the top left: the Depth Map being played's modifiers, one a line (hidden without any)
func _show_map_mods() -> void:
	%MapMods.visible = not Stats.map_mods.is_empty()
	%MapModsText.text = "\n".join(Stats.map_mods.map(func(mod): return mod.line()))
	%MapMods.reset_size()  # back down to its text after a longer list

# The XP bar under the belt, and the tray's skills icon while points are left to spend
func _refresh_level() -> void:
	%XpBar.max_value = Stats.xp_to_next()
	%XpBar.value = Stats.xp
	%XpBar.tooltip_text = "Level %d: %d / %d XP" % [Stats.level, Stats.xp, Stats.xp_to_next()]
	var unspent := _unspent_text()
	%SkillsIcon.visible = unspent != ""
	%SkillsIcon.tooltip_text = "%s (%s)" % [unspent, Controls.key_text(&"skills")]
	_refresh_tray()

# The tray beside the energy orb: shown only while it holds an icon
func _refresh_tray() -> void:
	%IconTray.visible = %SkillsIcon.visible or %HomeIcons.visible

func set_life(amount: float, max_amount: float) -> void:
	%LifeOrb.set_value(amount, max_amount)

func set_life_now(amount: float, max_amount: float) -> void:  # every frame (life regen): no animation
	%LifeOrb.set_value_now(amount, max_amount)

func set_energy(amount: float, max_amount: float) -> void:
	%EnergyOrb.set_value_now(amount, max_amount)

# The selected attack's square (Tab or a click switches it)
func show_attack(weapon: WeaponSettings, can_cycle: bool) -> void:
	%Attack.show_skill(weapon.display_name, weapon.icon)
	if can_cycle:
		%Attack.tooltip_text += "\n%s or click to switch" % Controls.key_text(&"cycle_attack")

var _charge_square := SkillSquare.new()  # the last of the abilities' squares
var _charge_shown: WeaponSettings

# The learned charged weapon (null = none): the dark sweep unwinds as it fills (1 = full)
func update_charge(weapon: WeaponSettings, charge: float) -> void:
	_charge_square.visible = weapon != null
	if weapon == null:
		return
	%Abilities.visible = true
	if weapon != _charge_shown:
		_charge_shown = weapon
		_charge_square.show_skill(weapon.display_name, weapon.icon)
	_charge_square.set_cooldown(1.0 - charge)

# One square per ability (buffs, Dash); update_abilities shows the learned ones and their cooldowns
func set_abilities(buffs: Array[BuffSettings]) -> void:
	_buffs = buffs
	for i in buffs.size():
		var square := SkillSquare.new()
		square.visible = false
		square.pressed.connect(ability_pressed.emit.bind(i))
		%Abilities.add_child(square)
	_charge_square.visible = false
	%Abilities.add_child(_charge_square)
	_show_keys()

var _buffs: Array[BuffSettings] = []

# Every key shown on screen (ability squares, belt slots, close buttons), after a rebind too
func _show_keys() -> void:
	for i in _buffs.size():
		%Abilities.get_child(i).show_skill(_buffs[i].display_name, _buffs[i].icon, Controls.key_text(Controls.ability_action(_buffs[i])))
	%CloseInventory.tooltip_text = "Close (%s)" % Controls.key_text(&"inventory")
	%CloseSkills.text = "Close (%s)" % Controls.key_text(&"skills")
	_refresh_level()
	_belt_shown = []  # the belt's key labels changed
	_refresh_inventory()

# states: [{learned, ready_in_ms, cooldown_ms, enough_energy}] in the same order as set_abilities
func update_abilities(states: Array) -> void:
	for i in states.size():
		var square: SkillSquare = %Abilities.get_child(i)
		var st: Dictionary = states[i]
		square.visible = st.learned
		square.disabled = st.ready_in_ms > 0 or not st.enough_energy
		square.set_cooldown(st.ready_in_ms / st.cooldown_ms if st.cooldown_ms > 0 else 0.0)
	%Abilities.visible = states.any(func(st): return st.learned)

# The belt (bottom bar) and, while open, the inventory panel
var _belt_shown := []  # what the belt last showed: rebuilt only when it changes (a coin pickup leaves it)

func _refresh_inventory() -> void:
	var belt := Inventory.slots(Inventory.BELT).map(func(st): return [st.id, st.n])
	if belt != _belt_shown:
		_belt_shown = belt
		_fill_slots(slots, Inventory.BELT)
	if not %InventoryPanel.visible:
		return
	_fill_slots(%BellyGrid, Inventory.BELLY)
	_fill_body()
	_refresh_stats()
	if %Transmuter.visible:
		_fill_slots(%TransmuterGrid, Inventory.TRANSMUTER)
		%Transmute.disabled = Inventory.transmuter_recipe() == null  # lights up when the cells match a recipe
	if %Shop.visible:
		_fill_slots(%SellGrid, Inventory.SELLING)
		var price := Inventory.selling_price()
		%SellAll.disabled = price == 0
		%SellAll.text = "Sell for %d" % price if price > 0 else "Sell"
	if %MapTable.visible:
		_fill_slots(%MapGrid, Inventory.MAP)
		%OpenMap.disabled = Inventory.item_in(Inventory.MAP, 0) == null
		_fill_map_details()
	for child in %ChestGrid.get_children():
		child.queue_free()
	if not %Chest.visible:
		return
	var stashed := Inventory.all_items().filter(func(item): return Inventory.stashed(item) > 0)
	var parts := Inventory.stash_parts()
	var counts := [stashed.size(), 0, 0, 0 if Inventory.item_in(Inventory.SCRATCH, 0) == null else 1]  # per tab
	for entry in parts:
		counts[_chest_tab_of(Inventory.get_item(entry.id))] += 1
	%Scratch.visible = _chest_tab == SCRATCH_TAB
	%ChestScroll.visible = not %Scratch.visible
	if %Scratch.visible:
		_fill_scratch()
	for i in CHEST_TABS.size():
		_chest_tabs[i].text = "%s  %d" % [CHEST_TABS[i], counts[i]]
	_chest_tabs[_chest_tab].button_pressed = true
	_fill_map_groups(parts)
	var shown := 0
	for item: ItemData in stashed if _chest_tab == ITEMS_TAB else []:
		var slot := _item_slot(item, Inventory.stashed(item))
		slot.pressed.connect(func():  # to the belt or belly, as a pickup would go
			_play_sounds({item: Inventory.take(item, -1 if Input.is_key_pressed(KEY_SHIFT) else 1)}))
		slot.where = Inventory.CHEST
		slot.key = item.id
		slot.set_drag_forwarding(_slot_drag.bind(Inventory.CHEST, item.id), _can_drop.bind(Inventory.CHEST, null), _drop.bind(Inventory.CHEST, null))
		_right_click_menu(slot, Inventory.CHEST, item.id)
		%ChestGrid.add_child(slot)
		shown += 1
	for i in parts.size():  # body parts and maps, one slot each; a click sends it to the belly
		var item := Inventory.get_item(parts[i].id)
		if _chest_tab_of(item) != _chest_tab or (item.opens_map and not _in_map_group(parts[i].rolls)):
			continue
		shown += 1
		var slot := _item_slot(item, 1, "", parts[i].rolls)
		slot.pressed.connect(func():
			var free := Inventory.slots(Inventory.BELLY).find_custom(func(st): return st.id == &"")
			if free != -1:
				_play_sounds({item: Inventory.move(Inventory.CHEST, i, Inventory.BELLY, free)}))
		slot.where = Inventory.CHEST
		slot.key = i
		slot.set_drag_forwarding(_slot_drag.bind(Inventory.CHEST, i), _can_drop.bind(Inventory.CHEST, i), _drop.bind(Inventory.CHEST, i))
		_right_click_menu(slot, Inventory.CHEST, i)
		%ChestGrid.add_child(slot)
	for i in maxi(CHEST_SLOTS - shown, 0):
		var empty := _empty_slot()
		empty.set_drag_forwarding(Callable(), _can_drop.bind(Inventory.CHEST, null), _drop.bind(Inventory.CHEST, null))
		%ChestGrid.add_child(empty)

# The Scratch tab: the part or map in its slot, its card beside it (no hovering), and below them every
# modifier in the chest that works on it, a click using one
func _fill_scratch() -> void:
	for place in [%ScratchGrid, %ScratchInfo, %ScratchTools]:
		for child in place.get_children():
			child.queue_free()
	_fill_slots(%ScratchGrid, Inventory.SCRATCH)
	var item := Inventory.item_in(Inventory.SCRATCH, 0)
	if item == null:
		%ScratchInfo.add_child(_scratch_note("Click a body part or Depth Map in the inventory to work on it here, or right-click one in the chest: To Scratch."))
		return
	%ScratchInfo.add_child(_info_card(item, Inventory.rolls_at(Inventory.SCRATCH, 0), true))
	for tool: ItemData in Inventory.all_items():
		if Inventory.stashed(tool) > 0 and Inventory.can_use_on(tool, Inventory.SCRATCH, 0):
			var slot := _item_slot(tool, Inventory.stashed(tool))
			slot.pressed.connect(func(): _use_on({where = Inventory.CHEST, key = tool.id}, Inventory.SCRATCH, 0))
			%ScratchTools.add_child(slot)
	if %ScratchTools.get_child_count() == 0:
		%ScratchInfo.add_child(_scratch_note("Nothing in the chest works on it."))

func _scratch_note(text: String) -> Label:
	var note := Label.new()
	note.text = text
	note.theme_type_variation = &"SkillText"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return note

# The chest's part or map at `index` into Scratch, shown there; what was there goes back to the chest first
func _to_scratch(index: int) -> void:
	var item := Inventory.item_at(Inventory.CHEST, index)
	if Inventory.item_in(Inventory.SCRATCH, 0):  # it goes to the chest's end, so `index` still points at the same one
		Inventory.move(Inventory.SCRATCH, 0, Inventory.CHEST, null)
	_chest_tab = SCRATCH_TAB
	_play_sounds({item: Inventory.move(Inventory.CHEST, index, Inventory.SCRATCH, 0)})

# Whether a map (its rolls) is in the Maps tab's group shown
func _in_map_group(rolls: Dictionary) -> bool:
	return _map_group == 0 or _map_group_of(rolls) == _map_group

func _map_group_of(rolls: Dictionary) -> int:
	return maxi(ceili(rolls.get("depth", 1) / float(MAP_GROUP)), 1)

# The Maps tab's depth group dropdown (All, 1-25, 26-50...: only groups holding maps, with their counts)
# and its Destroy button; hidden on the other tabs
func _fill_map_groups(parts: Array) -> void:
	var on_maps := _chest_tab == MAPS_TAB
	var dropdown: OptionButton = %MapGroups
	dropdown.visible = on_maps
	%DestroyMaps.visible = on_maps
	if not on_maps:
		return
	var counts := {}  # group: maps in it
	for p in parts:
		if Inventory.get_item(p.id).opens_map:
			counts[_map_group_of(p.rolls)] = counts.get(_map_group_of(p.rolls), 0) + 1
	if not counts.has(_map_group):
		_map_group = 0  # its maps are gone
	var groups := counts.keys()
	groups.sort()
	dropdown.clear()
	dropdown.add_item("All depths  (%d)" % counts.values().reduce(func(a, b): return a + b, 0), 0)
	for g in groups:
		dropdown.add_item("Depth %d-%d  (%d)" % [(g - 1) * MAP_GROUP + 1, g * MAP_GROUP, counts[g]], g)
	dropdown.select(dropdown.get_item_index(_map_group))
	%DestroyMaps.disabled = counts.is_empty()
	%DestroyMaps.tooltip_text = "Destroy all maps" if _map_group == 0 else "Destroy these maps"

# The chest's tabs, across its top row (the X sits at the right): only the view is split, the chest is one store
# A row of tabs in a panel's top corner (the chest's, the Games panel's): picked(index) when one is pressed
func _build_tabs(corner: Control, count: int, picked: Callable) -> Array[Button]:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)  # side by side
	row.position = Vector2(28, 28)  # 28 in from the side and top: the slots' bronze frames sit 28 in (25 margin + 3 px rim)
	var group := ButtonGroup.new()
	var tabs: Array[Button] = []
	for i in count:
		var tab := Button.new()
		tab.theme_type_variation = &"ChestTab"
		tab.toggle_mode = true
		tab.button_group = group
		tab.focus_mode = Control.FOCUS_NONE
		tab.custom_minimum_size = Vector2(96, 32)
		tab.pressed.connect(picked.bind(i))
		row.add_child(tab)
		tabs.append(tab)
	corner.add_child(row)
	return tabs

# Which chest tab an item lives in
func _chest_tab_of(item: ItemData) -> int:
	if item is PartData:
		return PARTS_TAB
	return MAPS_TAB if item.opens_map else ITEMS_TAB

# Belt or belly slots. Belt: numbered for keys 1-4, a click uses it, an item at 0 keeps its slot dimmed.
# Belly: at the home chest a click moves one to the chest (on its Scratch tab a part or map that can be worked on goes
# there, if it is empty), with the Transmuter, Map Table or shop open one
# into its cells, and back (Shift+click: the whole stack).
func _fill_slots(container: Container, where: StringName) -> void:
	for child in container.get_children():
		child.queue_free()
	var stacks := Inventory.slots(where)
	for i in stacks.size():
		var item := Inventory.item_in(where, i)
		var key := Controls.key_text(StringName("belt_%d" % (i + 1))) if where == Inventory.BELT else ""
		var slot: Control
		if item == null:
			slot = _empty_slot()
			if where == Inventory.BELT:
				slot.theme_type_variation = &"BarEmpty"
			if key != "":
				var label := _slot_label(key, Control.PRESET_TOP_LEFT)
				label.modulate = Color(1, 1, 1, 0.5)
				slot.add_child(label)
			slot.set_drag_forwarding(Callable(), _can_drop.bind(where, i), _drop.bind(where, i))
		else:
			var count: int = stacks[i].n
			var button := _item_slot(item, count, key, stacks[i].rolls)
			if where == Inventory.BELT:
				button.theme_type_variation = &"BarSquare"
				button.button_mask = MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT  # either click uses it
				button.pressed.connect(slot_used.emit.bind(i))
				if count == 0:
					button.modulate = Color(1, 1, 1, 0.4)
			else:
				button.pressed.connect(func():
					var amount := -1 if Input.is_key_pressed(KEY_SHIFT) else 1
					if %Chest.visible:
						if where == Inventory.BELLY and _chest_tab == SCRATCH_TAB and Inventory.item_in(Inventory.SCRATCH, 0) == null \
								and Inventory.fits(Inventory.SCRATCH, 0, item, Inventory.rolls_at(where, i)):
							_play_sounds({item: Inventory.move(where, i, Inventory.SCRATCH, 0)})
							return
						if where != Inventory.SCRATCH:
							_chest_tab = _chest_tab_of(item)  # show where it went
						_play_sounds({item: Inventory.move(where, i, Inventory.CHEST, null, amount)})
					elif %Transmuter.visible or %MapTable.visible or %Shop.visible:  # belly <-> Transmuter, Map Table or shop cells
						var table := Inventory.TRANSMUTER if %Transmuter.visible else (Inventory.MAP if %MapTable.visible else Inventory.SELLING)
						var to := table if where == Inventory.BELLY else Inventory.BELLY
						var at := Inventory.slot_for(to, item)
						if at != -1:
							Inventory.move(where, i, to, at, amount))
			button.where = where
			button.key = i
			slot = button
			slot.set_drag_forwarding(_slot_drag.bind(where, i), _can_drop.bind(where, i), _drop.bind(where, i))
			if where == Inventory.BELLY:
				_right_click_menu(slot, where, i)
		container.add_child(slot)

# The body slots, placed like the robot (seen from behind: its left on the left); an empty slot
# says which part goes there. The jewellery's slots are small ones around it (in %Cogs, by body slot).
const BODY_LAYOUT := [&"", &"head", &"", &"weapon_arm", &"core", &"claw_arm", &"left_leg", &"", &"right_leg"]
const JEWELLERY_SLOTS := {6: ^"%Cogpiece", 7: ^"%LeftSprocket", 8: ^"%RightSprocket"}  # body slot -> its place
const SLOT_LABELS := {&"cogpiece": "Cog-\npiece", &"sprocket": "Sprock-\net"}  # where the name won't fit

func _fill_body() -> void:
	for child in %BodyGrid.get_children():
		child.queue_free()
	for part in BODY_LAYOUT:
		if part == &"":
			var gap := Control.new()
			gap.custom_minimum_size = BODY_SLOT_SIZE
			%BodyGrid.add_child(gap)
			continue
		var slot := _body_slot(Inventory.BODY_PARTS.find(part))
		slot.custom_minimum_size = BODY_SLOT_SIZE
		%BodyGrid.add_child(slot)
	for i in JEWELLERY_SLOTS:
		var place := get_node(JEWELLERY_SLOTS[i])
		for child in place.get_children():
			child.queue_free()
		var slot := _body_slot(i)
		slot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		place.add_child(slot)

func _body_slot(i: int) -> Control:
	var part := Inventory.BODY_PARTS[i]
	var item := Inventory.item_in(Inventory.BODY, i)
	var slot: Control
	if item:
		var item_slot := _item_slot(item, 1, "", Inventory.rolls_at(Inventory.BODY, i))
		item_slot.where = Inventory.BODY
		item_slot.key = i
		slot = item_slot
		slot.set_drag_forwarding(_slot_drag.bind(Inventory.BODY, i), _can_drop.bind(Inventory.BODY, i), _drop.bind(Inventory.BODY, i))
		_right_click_menu(slot, Inventory.BODY, i)
	else:
		slot = _empty_slot()
		var label := _slot_label(SLOT_LABELS.get(part, ItemSlot.PART_NAMES[part].replace(" ", "\n")), Control.PRESET_CENTER)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.modulate = Color(1, 1, 1, 0.5)
		slot.add_child(label)
		slot.set_drag_forwarding(Callable(), _can_drop.bind(Inventory.BODY, i), _drop.bind(Inventory.BODY, i))
	return slot

# The stats panel, beside the inventory (not at the home chest): the robot's numbers with every bonus
func _refresh_stats() -> void:
	if not %StatsPanel.is_visible_in_tree():
		return
	for child in %StatsList.get_children():
		child.queue_free()
	var w := Stats.selected_weapon()
	var n := Stats.attack_numbers(w)
	var resist := func(type): return "%d%%" % roundi(Stats.resistance(type))
	_stats_section("Character", [
		["Level", str(Stats.level)],
		["XP", "%d / %d" % [Stats.xp, Stats.xp_to_next()]]])
	var offense := [["Weapon", w.display_name]]
	var skill := Stats.skill(w.id)
	if skill:  # its level as it works now, and how much of that the parts add
		var bonus := Stats.bonus_levels(skill)
		offense.append(["Skill level", "%d (+%d)" % [Stats.effective_level(skill), bonus] if bonus > 0 else str(Stats.effective_level(skill))])
	offense.append(["Damage per hit", "%.1f" % n.damage])
	var per_hit: float = n.damage
	for element in n.added:
		offense.append(["Added %s damage" % {&"physical": "physical", &"fire": "fire", &"frost": "frost", &"lightning": "lightning"}[element], "%.1f" % n.added[element]])
		per_hit += n.added[element]
	if w.kind != WeaponSettings.Kind.CHARGE:
		offense.append_array([
			["Attacks per second", "%.2f" % (1.0 / n.cooldown)],
			["Damage per second", "%.1f" % (per_hit / n.cooldown)]])
	offense.append_array([
		["Life steal", "%d%%" % roundi(Stats.value(&"life_steal"))]])
	_stats_section("Offense", offense)
	_stats_section("Defense", [
		["Max life", "%d" % roundi(Stats.value(&"max_life"))],
		["Life regen", "%.1f /s" % Stats.value(&"life_regen")],
		["Defence", resist.call("physical")],
		["Frost resistance", resist.call("frost")],
		["Fire resistance", resist.call("fire")],
		["Lightning resistance", resist.call("lightning")]])
	_stats_section("Energy and more", [
		["Max energy", "%d" % roundi(Stats.value(&"max_energy"))],
		["Energy regen", "%.1f /s" % Stats.value(&"energy_regen")],
		["Move speed", "%d" % roundi(Stats.value(&"speed"))],
		["Dash speed", "%d" % roundi(Stats.value(&"dash_distance") / maxf(Stats.value(&"dash_seconds"), Player.MIN_DASH_SECONDS))],
		["Pickup range", "%d" % roundi(Stats.value(&"magnet_range"))],
		["Potion cooldown", "%.1f s" % Stats.value(&"potion_cooldown")]])

# One group of the stats panel: its title, then a line per [name, value]
func _stats_section(title: String, rows: Array) -> void:
	var section := VBoxContainer.new()
	section.add_theme_constant_override("separation", 0)
	var head := Label.new()
	head.text = title
	head.theme_type_variation = &"SkillName"
	section.add_child(head)
	for row in rows:
		var line := HBoxContainer.new()
		var name_label := Label.new()
		name_label.text = row[0]
		name_label.theme_type_variation = &"SkillText"
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(name_label)
		var value := Label.new()
		value.text = row[1]
		line.add_child(value)
		section.add_child(line)
	%StatsList.add_child(section)

# An item's slot: right-click opens its menu (_open_item_menu)
func _right_click_menu(slot: Control, where: StringName, key: Variant) -> void:
	slot.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			_open_item_menu(where, key))

enum PartMenu { RECOLOR, PLAIN, PREFIX_COLOR, DESTROY, TO_SCRATCH, PICK_UP, SELL }

# An item's right-click menu, at the mouse. With the shop or Games open: Sell first.
# A part or map in the chest that can be worked on: To Scratch. A body part: Recolor...
# (a colour picker), Plain (its own metal), Prefix colour (back to it); a shattered one can't be painted.
# Every item: Don't pick up, or Pick up again if the loot filter skips it. A part or map: Destroy... (asks first).
func _open_item_menu(where: StringName, key: Variant) -> void:
	var item := Inventory.item_at(where, key)
	var rolls := Inventory.rolls_at(where, key)
	var paintable := Inventory.can_change(rolls)
	var popup := PopupMenu.new()
	var price := Inventory.sell_price_at(where, key)
	if (shop_open() or games_open()) and price > 0:  # sell (the whole stack) to the shop
		popup.add_item(("Sell (%d)" if item.keeps_rolls() else "Sell all (%d each)") % price, PartMenu.SELL)
		popup.add_separator()
	if where == Inventory.CHEST and item.keeps_rolls() and Inventory.fits(Inventory.SCRATCH, 0, item, rolls):
		popup.add_item("To Scratch", PartMenu.TO_SCRATCH)
		popup.add_separator()
	if item is PartData:
		popup.add_item("Recolor...", PartMenu.RECOLOR)
		popup.add_item("Plain", PartMenu.PLAIN)
		popup.add_item("Prefix colour", PartMenu.PREFIX_COLOR)
		popup.set_item_disabled(popup.get_item_index(PartMenu.RECOLOR), not paintable)
		popup.set_item_disabled(popup.get_item_index(PartMenu.PLAIN), not paintable or Inventory.tint(rolls).a == 0.0)
		popup.set_item_disabled(popup.get_item_index(PartMenu.PREFIX_COLOR), not paintable or not rolls.has("color"))
		popup.add_separator()
	popup.add_item("Don't pick up" if Inventory.picks_up(item) else "Pick up again", PartMenu.PICK_UP)
	if item.keeps_rolls():
		popup.add_separator()
		popup.add_item("Destroy...", PartMenu.DESTROY)
	popup.id_pressed.connect(_item_menu_chosen.bind(where, key))
	popup.popup_hide.connect(popup.queue_free)
	add_child(popup)
	popup.popup(Rect2i(Vector2i(get_viewport().get_mouse_position()), Vector2i.ZERO))

func _item_menu_chosen(id: int, where: StringName, key: Variant) -> void:
	match id:
		PartMenu.RECOLOR:
			_open_recolor(where, key)
		PartMenu.PLAIN:
			Inventory.set_color(where, key, Color(1, 1, 1, 0))
		PartMenu.PREFIX_COLOR:
			Inventory.set_color(where, key, null)
		PartMenu.DESTROY:
			_ask_destroy(where, key)
		PartMenu.TO_SCRATCH:
			_to_scratch(key)
		PartMenu.PICK_UP:
			var item := Inventory.item_at(where, key)
			Inventory.set_picks_up(item, not Inventory.picks_up(item))
		PartMenu.SELL:
			Inventory.sell(where, key, true)

# A colour picker by the mouse for the body part at where/key: the part takes each colour as it is picked
func _open_recolor(where: StringName, key: Variant) -> void:
	var panel := PopupPanel.new()
	var picker := ColorPicker.new()
	picker.edit_alpha = false
	picker.sampler_visible = false
	picker.color_modes_visible = false
	picker.presets_visible = false
	picker.can_add_swatches = false
	var tint := Inventory.tint(Inventory.rolls_at(where, key))
	picker.color = Color(tint, 1.0) if tint.a > 0.0 else Color.WHITE
	picker.color_changed.connect(func(color: Color): Inventory.set_color(where, key, color))
	panel.add_child(picker)
	panel.popup_hide.connect(panel.queue_free)
	add_child(panel)
	panel.popup(Rect2i(Vector2i(get_viewport().get_mouse_position()), Vector2i.ZERO))

var _to_destroy := {}  # {where, key} of the part the warning asks about, or {first, last} depths of maps

# Asks before destroying every map in the chest in the Maps tab's group
func _ask_destroy_maps() -> void:
	var first := 1 if _map_group == 0 else (_map_group - 1) * MAP_GROUP + 1
	var last := 1 << 30 if _map_group == 0 else _map_group * MAP_GROUP
	var n := Inventory.stash_parts().filter(func(p): return Inventory.get_item(p.id).opens_map and p.rolls.get("depth", 0) >= first and p.rolls.get("depth", 0) <= last).size()
	_to_destroy = {first = first, last = last}
	%DestroyText.text = "Destroy %d map%s%s?\nThey are gone for good." % [n, "" if n == 1 else "s", "" if _map_group == 0 else " (depth %d-%d)" % [first, last]]
	%DestroyConfirm.show()

# Asks before destroying what is at where/key: a slot's whole stack, or a part or map (the chest's other
# stacks: nothing, as Inventory.destroy)
func _ask_destroy(where: StringName, key: Variant) -> void:
	var item := Inventory.item_at(where, key)
	if where == Inventory.CHEST and not key is int:
		return
	_to_destroy = {where = where, key = key}
	var rolls := Inventory.rolls_at(where, key)
	var what := Inventory.full_name(item, rolls) + (" (depth %d)" % rolls.depth if rolls.has("depth") else "")
	var n: int = 1 if where == Inventory.CHEST else Inventory.slots(where)[key].n
	if n > 1:
		what += " x%d" % n
	%DestroyText.text = "Destroy %s?\nIt is gone for good." % what
	%DestroyConfirm.show()

# Drag a slot onto another slot, or onto the chest. A belt slot let go anywhere else comes off the belt
# (what it holds goes to the belly); anything else let go outside the panels drops one of it on the floor.
var _dragged := {}  # {where, key} while dragging a slot

func _slot_drag(_at: Vector2, where: StringName, key: Variant) -> Variant:
	var item: ItemData = Inventory.item_at(where, key)
	var preview := TextureRect.new()
	preview.texture = Inventory.icon(item, Inventory.rolls_at(where, key))
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.size = SLOT_SIZE * 0.8
	preview.position = -preview.size / 2  # centred on the pointer, so the item is what's aimed
	preview.modulate = Color(1, 1, 1, 0.8)
	var holder := Control.new()  # the preview's corner sits on the pointer: the icon is offset inside it
	holder.add_child(preview)
	set_drag_preview(holder)
	_dragged = {where = where, key = key}
	return _dragged

func _can_drop(_at: Vector2, data: Variant, where: StringName, key: Variant) -> bool:
	if not (data is Dictionary and data.has("where")):
		return false
	if _is_reroll(data, where, key) or _heats(data, where, key) or _polishes(data, where, key) \
			or _modifies_map(data, where, key) or _sockets(data, where, key) or _copies(data, where, key):
		return true
	if where == Inventory.CHEST:
		return data.where != Inventory.CHEST
	var item: ItemData = Inventory.item_at(data.where, data.key)
	if where == Inventory.SCRATCH and data.where != Inventory.CHEST and item.keeps_rolls():
		return true  # one that can't be worked on goes to its own tab (_drop)
	return Inventory.fits(where, key, item, Inventory.rolls_at(data.where, data.key))

func _drop(_at: Vector2, data: Variant, where: StringName, key: Variant) -> void:
	if _use_on(data, where, key):
		return
	var item: ItemData = Inventory.item_at(data.where, data.key)
	if where == Inventory.SCRATCH and not Inventory.fits(where, key, item, Inventory.rolls_at(data.where, data.key)):
		where = Inventory.CHEST
		key = null
	if where == Inventory.CHEST:
		_chest_tab = _chest_tab_of(item)  # show where it went
	var moved := Inventory.move(data.where, data.key, where, key)
	if Inventory.CHEST in [where, data.where]:
		_play_sounds({item: moved})

# The item at data's place used on the item at where/key, if it does something there: a reroll, coal, chromium, a map
# modifier, a gem socketed or an Echostone's copies; false if it does nothing there
func _use_on(data: Dictionary, where: StringName, key: Variant) -> bool:
	var item: ItemData = Inventory.item_at(data.where, data.key)
	if _is_reroll(data, where, key):
		match Inventory.reroll(data.where, data.key, where, key):
			&"rerolled":
				_play_sounds({item: 1})  # the die's sound
			&"shattered":
				_play_stream(SHATTER_SOUND)
	elif _heats(data, where, key):
		if Inventory.heat(data.where, data.key, where, key):
			_play_sounds({item: 1})
	elif _polishes(data, where, key):
		if Inventory.polish(data.where, data.key, where, key):
			_play_sounds({item: 1})
	elif _modifies_map(data, where, key):
		if Inventory.modify_map(data.where, data.key, where, key):
			_play_sounds({item: 1})
	elif _sockets(data, where, key):
		if Inventory.socket(data.where, data.key, where, key):
			_play_sounds({item: 1})
	elif _copies(data, where, key):
		var target := Inventory.item_at(where, key)
		var made := Inventory.copy_item(data.where, data.key, where, key)
		if made > 0:
			_play_sounds({target: made})
	else:
		return false
	return true

# Coal dragged onto a body part it can raise
func _heats(data: Dictionary, where: StringName, key: Variant) -> bool:
	return key != null and Inventory.can_heat(Inventory.item_at(data.where, data.key), where, key)

# Chromium dragged onto a body part it can improve
func _polishes(data: Dictionary, where: StringName, key: Variant) -> bool:
	return key != null and Inventory.can_polish(Inventory.item_at(data.where, data.key), where, key)

# A Reroll Die or Map Modifier dragged onto a Depth Map
func _modifies_map(data: Dictionary, where: StringName, key: Variant) -> bool:
	return key != null and Inventory.can_modify_map(Inventory.item_at(data.where, data.key), where, key)

# An Echostone dragged onto an item in the belly, with room for its copies
func _copies(data: Dictionary, where: StringName, key: Variant) -> bool:
	return Inventory.can_copy(Inventory.item_at(data.where, data.key), where, key)

# A gem dragged onto a body part with an empty socket
func _sockets(data: Dictionary, where: StringName, key: Variant) -> bool:
	return key != null and Inventory.can_socket(Inventory.item_at(data.where, data.key), where, key)

# A Reroll Die or pearl dragged onto a body part it rerolls (a chest slot with no key is the chest itself)
func _is_reroll(data: Dictionary, where: StringName, key: Variant) -> bool:
	return key != null and Inventory.can_reroll(Inventory.item_at(data.where, data.key), where, key)

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and not _dragged.is_empty():
		if not get_viewport().gui_is_drag_successful():  # let go off a slot
			if _dragged.where == Inventory.BELT:
				Inventory.clear_belt_slot(_dragged.key)
			elif not _over_panel(get_viewport().get_mouse_position()):
				item_dropped.emit(_dragged.where, _dragged.key)
		_dragged = {}

# Whether `at` is on an open panel (a drag let go there is no drop on the floor)
func _over_panel(at: Vector2) -> bool:
	for dock: Control in [%Left, %Right]:
		for panel: Control in dock.get_children():
			if panel.visible and panel.get_global_rect().has_point(at):
				return true
	return false

func _empty_slot() -> Panel:
	var slot := Panel.new()
	slot.custom_minimum_size = SLOT_SIZE
	slot.theme_type_variation = &"EmptySlot"
	return slot

# One item as a square slot: icon, count bottom-right, optional key top-left
func _item_slot(item: ItemData, count: int, key := "", rolls := {}) -> ItemSlot:
	var slot := ItemSlot.new()
	slot.theme_type_variation = &"InvSlot"
	slot.item = item
	slot.rolls = rolls
	slot.custom_minimum_size = SLOT_SIZE
	slot.focus_mode = Control.FOCUS_NONE
	slot.tooltip_text = item.display_name  # any text turns the hover popup on (ItemSlot draws it)
	var icon := TextureRect.new()
	icon.texture = Inventory.icon(item, rolls)
	icon.material = Inventory.icon_material(rolls)
	var map_theme: WorldTheme = Inventory.map_theme(rolls) if item.opens_map else null
	if map_theme:  # a Depth Map: its card's frame in its theme's colour, as on the full card
		icon.material = ShaderMaterial.new()
		icon.material.shader = MAP_ICON_SHADER
		icon.material.set_shader_parameter("frame_color", map_theme.card_tint)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # shrunk cleanly where the sheet has mipmaps (the tilted map card)
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	slot.add_child(icon)
	if Inventory.procured(rolls):  # a Procured part's slot: the noise of its card, finer
		slot.material = ShaderMaterial.new()
		slot.material.shader = ItemSlot.PROCURED_CARD_SHADER
		slot.material.set_shader_parameter("shine_color", Inventory.grade_color(rolls))
		slot.material.set_shader_parameter("scale", PROCURED_SLOT_NOISE)
	if item is PartData:
		_add_sockets(slot, item as PartData, rolls)
	if key != "":
		slot.add_child(_slot_label(key, Control.PRESET_TOP_LEFT))
	if item.stack_size > 1:
		slot.add_child(_slot_label("x%d" % count, Control.PRESET_BOTTOM_RIGHT))
	if not Inventory.picks_up(item):  # the loot filter skips it: faded
		icon.modulate.a = SKIPPED_ALPHA
	return slot

# The panels, one on each side so the middle stays clear: the inventory (body and belly, I) on the right;
# on the left the character stats (C), or a station's panel in their place (the chest, Transmuter, Map
# Table, shop, Games). The game keeps running while they are open.
func inventory_open() -> bool:
	return %Own.visible

func stats_open() -> bool:
	return %StatsPanel.visible

func panels_open() -> bool:
	return %InventoryPanel.visible

# The inventory, with a station's panel on the left if one is given (it takes the stats' place)
func show_inventory(with_chest: bool, with_transmuter := false, with_map := false, with_shop := false, with_games := false) -> void:
	%Own.show()
	%Chest.visible = with_chest
	%Transmuter.visible = with_transmuter
	%MapTable.visible = with_map
	%Shop.visible = with_shop
	%Games.visible = with_games
	ItemSlot.selling = with_shop or with_games
	if with_chest or with_transmuter or with_map or with_shop or with_games:
		%StatsPanel.hide()
	_panels_changed()

# The inventory and any station's panel closed (the stats stay)
func close_inventory() -> void:
	_close_stations()
	%Own.hide()
	_panels_changed()

# The character stats on the left, closing a station's panel there
func show_stats() -> void:
	_close_stations()
	%StatsPanel.show()
	_panels_changed()

# The home chest closed (walked away, or closed by the game): the inventory with it, if its panel was open
func chest_closed() -> void:
	if %Chest.visible:
		close_inventory()

func hide_stats() -> void:
	%StatsPanel.hide()
	_panels_changed()

func _close_stations() -> void:
	for panel in [%Chest, %Transmuter, %MapTable, %Shop, %Games]:
		panel.hide()
	ItemSlot.selling = false

func _panels_changed() -> void:
	%InventoryPanel.visible = %Own.visible or %Left.get_children().any(func(p): return p.visible)
	if not %InventoryPanel.visible:
		%DestroyConfirm.hide()
	_refresh_inventory()
	_refresh_shop()
	_refresh_games()

# Under Open map: the map on the table, its depth and each modifier (what it makes harder and pays)
func _fill_map_details() -> void:
	for child in %MapDetails.get_children():
		child.queue_free()
	var item := Inventory.item_in(Inventory.MAP, 0)
	if item == null:
		return
	%MapDetails.add_child(MapCard.make(Inventory.rolls_at(Inventory.MAP, 0)))  # the map on the table: its card

# The home icons (Shop, Transmuter, Map Table): shown only at home
func show_home_icons(shown: bool) -> void:
	%HomeIcons.visible = shown
	_refresh_tray()
	if not shown:  # leaving home closes what they opened
		if %Transmuter.visible or %MapTable.visible or %Shop.visible or %Games.visible:
			hide_inventory()


# The home shop, beside the inventory: one square per offer with its price under it and how many are
# left (a click buys one), then the cells of things to sell and Sell
func shop_open() -> bool:
	return %InventoryPanel.visible and %Shop.visible

func show_shop() -> void:
	show_inventory(false, false, false, true)

func _refresh_shop() -> void:
	if not shop_open():
		return
	for child in %Offers.get_children():
		child.queue_free()
	var money := Inventory.money()
	%Money.text = "%d coins" % money
	for entry in Inventory.shop_offers():
		var left := Inventory.shop_left(entry)
		%Offers.add_child(_shop_offer(_item_slot(entry.item, left), entry.price, left > 0 and money >= entry.price, func():
			if Inventory.buy(entry):
				_play_sounds({entry.item: 1})))

# The Games panel (its home icon), beside the inventory. No Returns: one unseen body part of each kind, always in
# stock; a click buys one, rolled only then (Inventory.buy_blind), and shows it under them as Last bought.
func games_open() -> bool:
	return %InventoryPanel.visible and %Games.visible

func show_games() -> void:
	show_inventory(false, false, false, false, true)

func _refresh_games() -> void:
	if not games_open():
		return
	for box in [%BlindOffers, %BlindLast]:
		for child in box.get_children():
			child.queue_free()
	var money := Inventory.money()
	%GamesMoney.text = "%d coins" % money
	var price := Inventory.blind_price()
	for part: PartData in Inventory.blind_parts():
		%BlindOffers.add_child(_shop_offer(_item_slot(part, 1, "", BLIND_ROLLS), price, money >= price, func():
			var rolls := Inventory.buy_blind(part)
			if not rolls.is_empty():
				_blind_last = {id = part.id, rolls = rolls}
				_play_sounds({part: 1})
				_refresh_games()))
	%BlindLastTitle.visible = not _blind_last.is_empty()
	if _blind_last.is_empty():
		return
	var part: ItemData = Inventory.get_item(_blind_last.id)
	var slot := _item_slot(part, 1, "", _blind_last.rolls)
	slot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	%BlindLast.add_child(slot)
	var card := _info_card(part, _blind_last.rolls)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	%BlindLast.add_child(card)

# An item's card without its picture (beside its slot: Scratch, Last bought), wrapped to the panel's width
func _info_card(item: ItemData, rolls: Dictionary, with_ranges := false) -> Control:
	var shown := ItemSlot.new()  # only to build its card
	shown.item = item
	shown.rolls = rolls
	var card := shown.make_card(false, with_ranges)
	shown.free()
	for label: Label in card.find_children("*", "Label", true, false):
		if not label.get_parent() is HBoxContainer:  # a stat with its range sees to its own wrapping
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return card

# One thing for sale: its slot (a click buys it), its price under it; faded when it can't be bought.
# Items dragged onto it are sold, as onto the shop.
func _shop_offer(slot: Button, price: int, can_buy: bool, buy: Callable) -> VBoxContainer:
	var offer := VBoxContainer.new()
	offer.add_theme_constant_override("separation", 4)
	slot.disabled = not can_buy
	if slot.disabled:
		slot.modulate = Color(1, 1, 1, 0.4)
	slot.pressed.connect(buy)
	slot.set_drag_forwarding(Callable(), _can_stage, _stage)
	offer.add_child(slot)
	var label := Label.new()
	label.text = "%d" % price
	label.theme_type_variation = &"SkillText"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	offer.add_child(label)
	return offer

# An item dragged onto the shop (not onto one of its cells): into the first cell it fits, if the shop buys it
func _can_stage(_at: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("where") and data.where != Inventory.SELLING \
		and Inventory.slot_for(Inventory.SELLING, Inventory.item_at(data.where, data.key)) != -1 \
		and Inventory.fits(Inventory.SELLING, 0, Inventory.item_at(data.where, data.key))

func _stage(_at: Vector2, data: Variant) -> void:
	var item := Inventory.item_at(data.where, data.key)
	Inventory.move(data.where, data.key, Inventory.SELLING, Inventory.slot_for(Inventory.SELLING, item))

func _process(_delta: float) -> void:
	if shop_open():  # the restock countdown
		var seconds := Inventory.shop_restock_seconds()
		@warning_ignore("integer_division")
		%Restock.text = "Restocks in %d:%02d" % [seconds / 60, seconds % 60]

# The home portal: which depth of the stitched path to go to (any reached; the path's own first)
func show_depth_picker(depth: int, deepest: int) -> void:
	%DepthSpin.max_value = deepest
	%DepthSpin.value = depth
	%DepthNote.text = "Deepest reached: %d" % deepest
	%DepthPicker.show()

func hide_depth_picker() -> void:
	%DepthPicker.hide()

func depth_picker_open() -> bool:
	return %DepthPicker.visible

func _choose_depth() -> void:
	var typed: String = %DepthSpin.get_line_edit().text
	if typed.is_valid_int():  # a typed number counts too, Enter pressed or not
		%DepthSpin.value = int(typed)
	hide_depth_picker()
	depth_chosen.emit(int(%DepthSpin.value))

# --- quests ---

# What the NPC says: the reward of a finished quest, a new one, or how those under way stand (one after another); or that he
# has none
func show_talk(npc: Npc) -> void:
	hide_inventory()
	_talk_npc = npc
	_talk_state = npc.state()
	match _talk_state:
		QuestMarker.State.NEW:
			_talk_quests = [Quests.offered()]
		QuestMarker.State.UNDERWAY:
			_talk_quests = Quests.unfinished()
		QuestMarker.State.DONE:
			_talk_quests = Quests.done()
		_:
			_talk_quests = [null]
	_talk_about()
	%Talk.show()

# The first of _talk_quests
func _talk_about() -> void:
	var quest: QuestData = _talk_quests[0]
	%TalkName.text = Npc.NAME
	%TalkTitle.visible = quest != null
	%TalkGoal.text = ""
	%TalkReward.text = ""
	_show_finds(%TalkFinds, quest)
	if quest:
		%TalkTitle.text = quest.title
		if quest.reward_text() != "":
			%TalkReward.text = "Reward: " + quest.reward_text()
	match _talk_state:
		QuestMarker.State.NEW:
			_talk_pages = quest.pages(quest.offer)
			%TalkGoal.text = quest.goal.text()
			_talk_answer = "Accept"
		QuestMarker.State.UNDERWAY:
			_talk_pages = quest.pages(quest.underway)
			%TalkGoal.text = quest.goal.progress_text(Quests.got(quest))
			%TalkReward.text = ""
			_talk_answer = "Next" if _talk_quests.size() > 1 else ""
		QuestMarker.State.DONE:
			_talk_pages = quest.pages(quest.done)
			_talk_answer = "Take reward"
		_:
			_talk_pages = [_talk_npc.no_quest]
			_talk_answer = ""
	%TalkClose.text = "Not now" if _talk_state in [QuestMarker.State.NEW, QuestMarker.State.DONE] else "Close"
	_turn_page()

# The next page of what he says; the goal, the reward and the answer come with the last one
func _turn_page() -> void:
	%TalkText.text = _talk_pages.pop_front()
	var last := _talk_pages.is_empty()
	%TalkGoal.visible = last and %TalkGoal.text != ""
	%TalkFinds.visible = %TalkGoal.visible and %TalkFinds.get_child_count() > 0
	%TalkReward.visible = last and %TalkReward.text != ""
	%TalkYes.visible = not last or _talk_answer != ""
	%TalkYes.text = _talk_answer if last else "Next"

func hide_talk() -> void:
	%Talk.hide()
	talk_closed.emit()

func talk_open() -> bool:
	return %Talk.visible

func _answer() -> void:
	if not _talk_pages.is_empty():
		_turn_page()
		return
	var quest: QuestData = _talk_quests.pop_front()
	match _talk_state:
		QuestMarker.State.NEW:
			hide_talk()
			Quests.accept(quest)
		QuestMarker.State.UNDERWAY:
			_talk_about()
		QuestMarker.State.DONE:
			reward_claimed.emit(quest)
			if _talk_npc.state() in [QuestMarker.State.NEW, QuestMarker.State.DONE]:  # he has more
				show_talk(_talk_npc)
			else:
				hide_talk()

# A picture of each thing the quest asks for, only its shape until it is found
func _show_finds(row: Control, quest: QuestData) -> void:
	for old in row.get_children():
		row.remove_child(old)
		old.queue_free()
	if quest == null:
		return
	for thing in quest.goal.finds():
		var found := mini(Quests.got(quest).get(thing.item.id, 0), thing.amount)
		var picture := TextureRect.new()
		picture.texture = thing.item.icon()
		picture.custom_minimum_size = Vector2.ONE * FIND_PX
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		if found < thing.amount:
			picture.material = ShaderMaterial.new()
			picture.material.shader = SILHOUETTE
		row.add_child(picture)
		if thing.amount > 1:
			var label := Label.new()
			label.theme_type_variation = &"SlotLabel"
			label.text = "%d/%d" % [found, thing.amount]
			label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
			label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			label.grow_vertical = Control.GROW_DIRECTION_BEGIN
			picture.add_child(label)

# Under the minimap: the quests under way, each with its count or that it is done
func _refresh_quests() -> void:
	for old in %QuestTracks.get_children():
		%QuestTracks.remove_child(old)
		old.queue_free()
	for quest: QuestData in Quests.under_way:
		var track := QUEST_TRACK.instantiate()
		%QuestTracks.add_child(track)
		_show_finds(track.get_node("%Finds"), quest)
		track.get_node("%Plate").visible = track.get_node("%Finds").get_child_count() > 0
		track.get_node("%Title").text = quest.title
		var done := Quests.is_done(quest)
		var gear := Color(QuestMarker.COLORS[QuestMarker.State.DONE if done else QuestMarker.State.UNDERWAY], 1.0)  # as over his head
		track.get_node("%Gear").self_modulate = gear
		var progress: Label = track.get_node("%Progress")
		progress.text = "Done: " + Npc.NAME + " is at your home" if done else quest.goal.progress_text(Quests.got(quest))
		if done:
			progress.add_theme_color_override("font_color", gear.lightened(0.3))

# Every panel closed
func hide_inventory() -> void:
	_close_stations()
	%Own.hide()
	%StatsPanel.hide()
	_panels_changed()

# Item sounds for a move to or from the home chest (item -> amount moved)
func _play_sounds(moves: Dictionary) -> void:
	for stream in ItemData.sounds_for(moves):
		_play_stream(stream)

func _play_stream(stream: AudioStream) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.finished.connect(player.queue_free)
	add_child(player)
	player.play()

# A body part's gem sockets, shown only while its slot is hovered: centered over the slot, filling
# SOCKETS_SPAN of it, two to a row, always the size of a 2x2 grid. Empty sockets faded.
func _add_sockets(slot: Control, part: PartData, rolls: Dictionary) -> void:
	var count: int = PartData.SOCKETS.get(part.part, 0)
	if count == 0 or Inventory.is_shattered(rolls):
		return
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.hide()
	var grid := GridContainer.new()
	grid.columns = mini(count, 2)
	grid.add_theme_constant_override("h_separation", 0)
	grid.add_theme_constant_override("v_separation", 0)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(grid)
	var gems := Inventory.gems(rolls)
	for i in count:
		var socket := TextureRect.new()
		socket.texture = SOCKET_TEXTURE
		socket.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		socket.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		socket.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if i < gems.size():
			var gem := TextureRect.new()
			gem.texture = Inventory.get_item(gems[i]).icon()
			gem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			gem.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var inset := (1.0 - SOCKET_GEM) / 2.0  # in the socket's hole
			gem.anchor_left = inset
			gem.anchor_top = inset
			gem.anchor_right = 1.0 - inset
			gem.anchor_bottom = 1.0 - inset
			socket.add_child(gem)
		else:
			socket.modulate.a = EMPTY_SOCKET_ALPHA
		grid.add_child(socket)
	slot.add_child(center)
	slot.mouse_entered.connect(func():
		var side := minf(slot.size.x, slot.size.y) * SOCKETS_SPAN / 2.0  # sized to the slot as it is now
		for socket: Control in grid.get_children():
			socket.custom_minimum_size = Vector2(side, side)
		center.show())
	slot.mouse_exited.connect(center.hide)

func _slot_label(text: String, corner: Control.LayoutPreset) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"SlotLabel"
	label.set_anchors_and_offsets_preset(corner, Control.PRESET_MODE_MINSIZE, 4)
	return label

# Credits (main menu): ATTRIBUTION.md as a card. Each "## " heading is a section; a table's rows become
# name - who / where lines (file paths left out); a section without a table shows its first paragraph.
func _build_credits() -> void:
	var file := FileAccess.open(CREDITS_FILE, FileAccess.READ)
	if file == null:
		%CreditsList.add_child(_credit_text("The credits file is missing."))
		return
	var sections := []  # [{title, rows: [[name, who]], text}]
	var paragraph := ""
	for raw in file.get_as_text().split("\n"):
		var line := _plain(raw)
		if raw.begins_with("## "):
			sections.append({title = line.substr(3), rows = [], text = ""})
		elif sections.is_empty():
			continue
		elif raw.begins_with("|"):
			if raw.begins_with("|---") or sections[-1].get("header_done", false) == false:
				sections[-1].header_done = raw.begins_with("|---")  # the row above |---| is the header
				continue
			var cells := Array(raw.split("|")).slice(1, -1).filter(func(c): return not c.strip_edges().begins_with("`"))
			cells = cells.map(func(c): return _plain(c).strip_edges())
			if not cells.is_empty():
				sections[-1].rows.append([cells[0], "  -  ".join(cells.slice(1))])
		elif line.strip_edges() == "":
			if paragraph != "" and sections[-1].text == "":
				sections[-1].text = paragraph
			paragraph = ""
		else:
			paragraph = (paragraph + " " + line.strip_edges()).strip_edges()
	if paragraph != "" and sections[-1].text == "":
		sections[-1].text = paragraph
	for section in sections:
		%CreditsList.add_child(_card_section(section.title, section.rows, section.text))

# Settings (main menu): every control and what it does. Keys (Controls) have a button each: click it,
# then press the new key (an action that had that key takes the old one); the mouse is fixed.
func _build_controls() -> void:
	for child in %SettingsList.get_children():
		child.queue_free()
	var mouse := {
		"Moving": [["Left click", "Walk there; on a chest or item, walk up and open or pick it up"]],
		"Fighting": [["Left click a monster", "Attack it (hold to keep attacking)"],
			["Right click, or Shift + left click", "Attack toward the pointer (hold to keep attacking)"]],
		"Inventory": [["Drag", "Move an item or part"],
			["Click", "Move one to or from the chest, Transmuter, Map Table or shop"],
			["Shift + click", "Move the whole stack"],
			["Right click a part or map", "Destroy it (asks first)"]],
		"Other": [["Mouse wheel", "Zoom in and out"]],
	}
	var audio := _card_section("Sound", [])
	audio.add_child(_volume_row())
	%SettingsList.add_child(audio)
	var groups: Array[String] = ["Moving", "Fighting", "Abilities", "Belt", "Screens", "Inventory", "Other"]
	for group in groups:
		var block := _card_section(group, mouse.get(group, []))
		for a in Controls.actions().filter(func(a): return a[2] == group):
			block.add_child(_key_row(a[0], a[1]))
		if block.get_child_count() > 1:
			%SettingsList.add_child(block)
	var reset := Button.new()
	reset.text = "Reset keys to defaults"
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reset.custom_minimum_size = Vector2(225, 48)
	reset.pressed.connect(func(): Controls.reset_all(); _build_controls())
	%SettingsList.add_child(reset)

var _rebinding := &""  # the action waiting for its new key

# Master volume: a slider where the key buttons sit, and its percent
func _volume_row() -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 25)
	var slider := HSlider.new()
	slider.custom_minimum_size = Vector2(300, 36)
	slider.max_value = 100
	slider.step = 5
	slider.value = roundf(Music.master_volume() * 100)
	slider.focus_mode = Control.FOCUS_NONE
	line.add_child(slider)
	var text := _credit_text("Master volume: %d%%" % slider.value)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(text)
	slider.value_changed.connect(func(v):
		Music.set_master_volume(v / 100.0)
		text.text = "Master volume: %d%%" % v)
	return line

func _key_row(action: StringName, what: String) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 25)
	var cell := HBoxContainer.new()
	cell.custom_minimum_size.x = 300
	cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER  # a two-line description doesn't stretch the button
	var button := Button.new()
	button.text = "Press a key" if action == _rebinding else Controls.key_text(action)
	button.custom_minimum_size = Vector2(140, 36)
	button.tooltip_text = "Click, then press the new key"
	button.pressed.connect(func():
		_rebinding = action
		button.text = "Press a key")
	button.focus_exited.connect(func():
		if _rebinding == action:
			_rebinding = &""
			button.text = Controls.key_text(action))
	cell.add_child(button)
	line.add_child(cell)
	var text := _credit_text(what)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(text)
	return line

# One titled section of a menu card: rows of [name, text] side by side, or a paragraph
func _card_section(title_text: String, rows: Array, text := "") -> VBoxContainer:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 8)
	var title := Label.new()
	title.text = title_text
	title.theme_type_variation = &"SkillName"
	title.add_theme_color_override("font_color", TAB_COLORS[&"core"])  # the theme's bronze
	block.add_child(title)
	if rows.is_empty() and text != "":
		block.add_child(_credit_text(text))
	for row in rows:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 25)
		var label := Label.new()
		label.text = row[0]
		label.custom_minimum_size.x = 300
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.add_child(label)
		var who := _credit_text(row[1])
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		who.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		line.add_child(who)
		block.add_child(line)
	return block

func _credit_text(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"SkillText"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

# Markdown to plain text: links keep their words, `code` and (`paths`) go, **bold** marks go
static func _plain(text: String) -> String:
	var regex := RegEx.new()
	regex.compile("\\s*\\(`[^`]*`\\)")
	text = regex.sub(text, "", true)
	regex.compile("\\[([^\\]]+)\\]\\([^)]+\\)")
	text = regex.sub(text, "$1", true)
	return text.replace("`", "").replace("**", "")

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
	if w.kind == WeaponSettings.Kind.CHARGE:
		row.add_child(_stat_tile(_number(n.damage + n.added.values().reduce(func(a, b): return a + b, 0.0)), "damage"))
		row.add_child(_stat_tile("%d%%" % floori(Stats.charge * 100), "charged"))
	else:
		row.add_child(_stat_tile(_number(n.damage), "damage"))
		row.add_child(_stat_tile(_number(n.damage / n.cooldown), "damage / s"))
		row.add_child(_stat_tile("%.2f s" % n.cooldown, "cooldown"))
		row.add_child(_stat_tile(_number(n.energy) if n.energy > 0 else "free", "energy"))
	if w.kind in [WeaponSettings.Kind.RING, WeaponSettings.Kind.NAPALM]:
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

# "Tier 2", plus "- opens at level 10" (or "at depth 200") until it is open
func _tier_header(tier: int) -> Label:
	var label := Label.new()
	label.text = "Tier %d" % tier
	if Stats.level < Stats.TIER_LEVEL[tier]:
		label.text += "  -  opens at level %d" % Stats.TIER_LEVEL[tier]
		label.modulate = Color(1, 1, 1, 0.6)
	elif Stats.max_depth < Stats.TIER_DEPTH.get(tier, 1):
		label.text += "  -  opens at depth %d" % Stats.TIER_DEPTH[tier]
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
	var bonus := Stats.bonus_levels(skill)
	var working := level + bonus  # with the parts' bonus levels
	if level == 0:
		value.text = "First point: " + skill.effect_text(1)
	elif skill.max_level == 0 or level < skill.max_level:
		var now := skill.effect_lines(working)
		var next := skill.effect_lines(working + 1)
		for i in now.size():
			now[i] += "   (next %s)" % next[i].get_slice(" ", 0)
		value.text = "\n".join(now)
	else:
		value.text = skill.effect_text(working) + "   (max)"
	if bonus > 0:
		value.text += "\n+%d from parts" % bonus
	progress.add_child(value)

	var plus := Button.new()
	plus.text = "+"
	plus.custom_minimum_size = Vector2(48, 48)
	plus.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	plus.focus_mode = Control.FOCUS_NONE
	plus.disabled = not Stats.can_spend(skill)
	if skill.tab == Stats.ATTRIBUTES:
		plus.tooltip_text = "Shift+click: %d points" % SHIFT_POINTS
	plus.pressed.connect(func():
		Stats.spend(skill, SHIFT_POINTS if skill.tab == Stats.ATTRIBUTES and Input.is_key_pressed(KEY_SHIFT) else 1))
	row.add_child(plus)
	return card

func _skill_note(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label
