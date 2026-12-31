extends Node
## The keyboard controls: every rebindable action, its default key, and the player's own choices,
## saved to save_path (kept apart from the player's progress, so Reset Player leaves them).
## The game asks Input for these actions; the Settings card lists and rebinds them.
## Innate abilities (Dash) get an action each, "ability_<id>", defaulting to their BuffSettings.key;
## the buffs share BUFF (the selected one) and CHANGE_BUFF. A key may carry Shift, Ctrl or Alt.

signal changed

var save_path := "user://controls.cfg"

# [action, what it does, its group in Settings, default key]
const ACTIONS := [
	[&"move_up", "Walk up", "Moving", KEY_W],
	[&"move_down", "Walk down", "Moving", KEY_S],
	[&"move_left", "Walk left", "Moving", KEY_A],
	[&"move_right", "Walk right", "Moving", KEY_D],
	[&"cycle_attack", "Change attack", "Fighting", KEY_TAB],
	[&"buff", "Activate the selected buff", "Abilities", KEY_E],
	[&"change_buff", "Change buff", "Abilities", KEY_TAB | KEY_MASK_SHIFT],
	[&"belt_1", "Use belt slot 1", "Belt", KEY_1],
	[&"belt_2", "Use belt slot 2", "Belt", KEY_2],
	[&"belt_3", "Use belt slot 3", "Belt", KEY_3],
	[&"belt_4", "Use belt slot 4", "Belt", KEY_4],
	[&"belt_5", "Use belt slot 5", "Belt", KEY_5],
	[&"inventory", "Inventory", "Screens", KEY_I],
	[&"character", "Character stats", "Screens", KEY_C],
	[&"skills", "Skills", "Screens", KEY_K],
	[&"close", "Close the open screen", "Screens", KEY_ESCAPE],
	[&"leave", "Leave to the menu", "Screens", KEY_Q | KEY_MASK_ALT],
	[&"reset_zoom", "Zoom back to normal", "Other", KEY_Z],
	[&"screen_capture", "Save a screen capture to Documents/My Games", "Other", KEY_F12],
]
const BUFFS_DIR := "res://buffs/settings/"
const BUFF := &"buff"

var _defaults := {}  # action -> keycode
var _labels := {}    # action -> [what it does, group]

func _ready() -> void:
	for a in ACTIONS:
		_add(a[0], a[1], a[2], a[3])
	for buff: BuffSettings in Stats.load_all(BUFFS_DIR):
		if buff.innate:  # Dash; the buffs share BUFF
			_add(ability_action(buff), buff.display_name, "Abilities", buff.key)
	var file := ConfigFile.new()
	if file.load(save_path) == OK:
		for action in file.get_section_keys("keys") if file.has_section("keys") else PackedStringArray():
			if _defaults.has(StringName(action)):
				_bind(StringName(action), file.get_value("keys", action))

# The key that casts `buff`: its own for an innate one, else the selected buff's
func ability_action(buff: BuffSettings) -> StringName:
	return StringName("ability_" + buff.id) if buff.innate else BUFF

# Every rebindable action in Settings order: [action, what it does, group]
func actions() -> Array:
	var list := []
	for action in _labels:
		list.append([action, _labels[action][0], _labels[action][1]])
	return list

# With any modifier held (KEY_MASK_SHIFT ...)
func keycode(action: StringName) -> Key:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			return event.get_keycode_with_modifiers()
	return KEY_NONE

# "E", "Space", "Shift+Tab", "-" when unbound
func key_text(action: StringName) -> String:
	var key := keycode(action)
	return OS.get_keycode_string(key) if key != KEY_NONE else "-"

# Give `action` this key; an action that had it takes this one's old key instead (a swap)
func rebind(action: StringName, key: Key) -> void:
	var old := keycode(action)
	for other in _defaults:
		if other != action and keycode(other) == key:
			_bind(other, old)
	_bind(action, key)
	_save()

func reset_all() -> void:
	for action in _defaults:
		_bind(action, _defaults[action])
	_save()

func _add(action: StringName, label: String, group: String, key: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	_defaults[action] = key
	_labels[action] = [label, group]
	_bind(action, key)

func _bind(action: StringName, key: Key) -> void:
	InputMap.action_erase_events(action)
	if key != KEY_NONE:
		var event := InputEventKey.new()
		event.keycode = (key & KEY_CODE_MASK) as Key
		event.shift_pressed = key & KEY_MASK_SHIFT != 0
		event.ctrl_pressed = key & KEY_MASK_CTRL != 0
		event.alt_pressed = key & KEY_MASK_ALT != 0
		InputMap.action_add_event(action, event)

func _save() -> void:
	var file := ConfigFile.new()
	for action in _defaults:
		file.set_value("keys", action, keycode(action))
	file.save(save_path)
	changed.emit()
