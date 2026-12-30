@tool
class_name KillGoal
extends QuestGoal
## Kill `amount` of a monster.

const ANY := "any"
const KILLS := &"kills"  # its count in `got`
const MONSTERS_DIR := "res://monsters/"

## Which monster; "any" counts them all
@export var monster := ANY
@export_range(1, 1000) var amount := 1

# The Inspector lists the monsters there are: every scene in monsters/
func _validate_property(property: Dictionary) -> void:
	if property.name == "monster":
		var names := PackedStringArray([ANY])
		for file in ResourceLoader.list_directory(MONSTERS_DIR):
			if file.ends_with(".tscn"):
				names.append(file.get_basename())
		property.hint = PROPERTY_HINT_ENUM
		property.hint_string = ",".join(names)

func text() -> String:
	return "Kill %d %s" % [amount, _what(amount)]

func progress_text(got: Dictionary) -> String:
	return "%s %d / %d" % [_what(2), got.get(KILLS, 0), amount]

func is_done(got: Dictionary) -> bool:
	return got.get(KILLS, 0) >= amount

func counts_kill(killed: Monster) -> bool:
	return monster == ANY or killed.scene_file_path.get_file().get_basename() == monster

func _what(count: int) -> String:
	return ("monster" if monster == ANY else monster).capitalize() + ("s" if count != 1 else "")
