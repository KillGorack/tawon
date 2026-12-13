extends Node
## The keyboard controls: every rebindable action, its default key, and the player's own choices,
## saved to save_path (kept apart from the player's progress, so Reset Player leaves them).
## The game asks Input for these actions; the Settings card lists and rebinds them.
## Abilities get an action each, "ability_<id>", defaulting to their BuffSettings.key.

signal changed

var save_path := "user://controls.cfg"

# [action, what it does, its group in Settings, default key]
const ACTIONS := [
	[&"move_up", "Walk up", "Moving", KEY_UP],
	[&"move_down", "Walk down", "Moving", KEY_DOWN],
	[&"move_left", "Walk left", "Moving", KEY_LEFT],
	[&"move_right", "Walk right", "Moving", KEY_RIGHT],
	[&"cycle_attack", "Change attack", "Fighting", KEY_TAB],
	[&"belt_1", "Use belt slot 1", "Belt", KEY_1],
	[&"belt_2", "Use belt slot 2", "Belt", KEY_2],
	[&"belt_3", "Use belt slot 3", "Belt", KEY_3],
	[&"belt_4", "Use belt slot 4", "Belt", KEY_4],
	[&"inventory", "Inventory", "Screens", KEY_I],
	[&"skills", "Skills", "Screens", KEY_K],
	[&"close", "Close the open screen; with none open, leave to the menu", "Screens", KEY_ESCAPE],
	[&"screen_capture", "Save a screen capture to Documents/My Games", "Other", KEY_F12],
]
const BUFFS_DIR := "res://Buffs/settings/"

var _defaults := {}  # action -> keycode
var _labels := {}    # action -> [what it does, group]

func _ready() -> void:
	for a in ACTIONS:
		_add(a[0], a[1], a[2], a[3])
	for buff: BuffSettings in Stats.load_all(BUFFS_DIR):
		# an innate one (Dash) by name; the others are the buff in use (one key, a buff chosen later)
		_add(ability_action(buff), buff.display_name if buff.innate else "Activate buff", "Abilities", buff.key)
	var file := ConfigFile.new()
	if file.load(save_path) == OK:
		for action in file.get_section_keys("keys") if file.has_section("keys") else []:
			if _defaults.has(StringName(action)):
				_bind(StringName(action), file.get_value("keys", action))

func ability_action(buff: BuffSettings) -> StringName:
	return StringName("ability_" + buff.id)

# Every rebindable action in Settings order: [action, what it does, group]
func actions() -> Array:
	var list := []
	for action in _labels:
		list.append([action, _labels[action][0], _labels[action][1]])
	return list

func keycode(action: StringName) -> Key:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			return event.keycode
	return KEY_NONE

# "E", "Space", "-" when unbound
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
		event.keycode = key
		InputMap.action_add_event(action, event)

func _save() -> void:
	var file := ConfigFile.new()
	for action in _defaults:
		file.set_value("keys", action, keycode(action))
	file.save(save_path)
	changed.emit()
