extends Node
## The player's characters (at most MAX). Each has its own folder of saves under DIR (Stats' progress,
## Inventory's belt, belly, body parts and home stations; HomeLayout's built home, Quests); the home chest and the shop are shared by
## all of them (Inventory.STASH_PATH). The one last played is remembered in LAST_FILE.

const DIR := "user://characters/"
const LAST_FILE := "user://characters.cfg"
const MAX := 6

var current := ""  # the folder of the character in use; "" = none yet

func _ready() -> void:
	var last := ConfigFile.new()
	last.load(LAST_FILE)
	var id: String = last.get_value("characters", "last", "")
	if not id in ids():
		id = ids()[0] if not ids().is_empty() else ""
	use(id)

# Folder names, oldest first
func ids() -> Array:
	if not DirAccess.dir_exists_absolute(DIR):  # a new install: none yet
		return []
	var list := Array(DirAccess.get_directories_at(DIR))
	list.sort_custom(func(a, b): return int(a) < int(b))
	return list

const ELEMENTS: Array[StringName] = [&"frost", &"fire", &"lightning"]  # skill tabs that make a build's element

# {name, level, depth, elements} of a character, read from its save; elements: the ELEMENTS tabs it has
# skill points in, most points first
func info(id: String) -> Dictionary:
	var file := ConfigFile.new()
	file.load(DIR + id + "/progress.cfg")
	var points := {}
	for skill_id in file.get_section_keys("skills") if file.has_section("skills") else PackedStringArray():
		var skill := Stats.skill(StringName(skill_id))
		if skill and skill.tab in ELEMENTS:
			points[skill.tab] = points.get(skill.tab, 0) + int(file.get_value("skills", skill_id))
	var elements := ELEMENTS.filter(func(e): return points.get(e, 0) > 0)
	elements.sort_custom(func(a, b): return points[a] > points[b])
	return {name = file.get_value("progress", "name", "Robot"), level = file.get_value("progress", "level", 1),
		depth = file.get_value("progress", "max_depth", 1), elements = elements}

# Plays as `id` from now on ("" = no character: nothing loads or saves)
func use(id: String) -> void:
	current = id
	var folder := DIR + id + "/" if id != "" else ""
	Stats.save_path = folder + "progress.cfg" if id != "" else ""
	Inventory.save_path = folder + "inventory.cfg" if id != "" else ""
	HomeLayout.save_path = folder + "home.cfg" if id != "" else ""
	Quests.save_path = folder + "quests.cfg" if id != "" else ""
	Stats.load_saved()
	Inventory.load_saved()
	HomeLayout.load_saved()
	Quests.load_saved()
	var last := ConfigFile.new()
	last.set_value("characters", "last", id)
	last.save(LAST_FILE)

# A new character called `player_name`, now in use; false when there are MAX already
func create(player_name: String) -> bool:
	if ids().size() >= MAX:
		return false
	var id := str(int(ids().back()) + 1 if not ids().is_empty() else 1)
	DirAccess.make_dir_recursive_absolute(DIR + id)
	var file := ConfigFile.new()
	file.set_value("progress", "name", player_name)
	file.save(DIR + id + "/progress.cfg")
	use(id)
	return true

# Deletes a character's saves for good (the shared chest stays); the oldest left is then in use
func delete(id: String) -> void:
	for file in DirAccess.get_files_at(DIR + id):
		DirAccess.remove_absolute(DIR + id + "/" + file)
	DirAccess.remove_absolute(DIR + id)
	if id == current:
		use(ids()[0] if not ids().is_empty() else "")
