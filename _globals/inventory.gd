extends Node
## What the player carries (the bag, up to the carry_limit stat of each item) and what is kept in the home
## chest (the stash, no limit). Both are kept between worlds and saved to save_path on every change.
## Every item file in ITEMS_DIR is known; the save stores item id -> count per section.

signal changed

const ITEMS_DIR := "res://Items/data/"
var save_path := "user://inventory.cfg"

var _items := {}  # id -> ItemData
var _bag := {}    # id -> int
var _stash := {}  # id -> int

func _ready() -> void:
	for file in ResourceLoader.list_directory(ITEMS_DIR):
		var item := load(ITEMS_DIR + file) as ItemData
		if item:
			_items[item.id] = item
	load_saved()

func get_item(id: StringName) -> ItemData:
	return _items[id]

func count(item: ItemData) -> int:
	return _bag.get(item.id, 0)

func stashed(item: ItemData) -> int:
	return _stash.get(item.id, 0)

func carry_limit() -> int:
	return int(Stats.value(&"carry_limit"))

func can_carry(item: ItemData) -> bool:
	return count(item) < carry_limit()

# Every known item, by sort_order
func all_items() -> Array[ItemData]:
	var list: Array[ItemData] = []
	list.assign(_items.values())
	list.sort_custom(func(a, b): return a.sort_order < b.sort_order)
	return list

# Items in the bag, by sort_order
func held() -> Array[ItemData]:
	var list: Array[ItemData] = []
	list.assign(all_items().filter(func(item): return count(item) > 0))
	return list

# Adds up to the carry limit; returns how many fit
func add(item: ItemData, amount := 1) -> int:
	var fits := mini(amount, carry_limit() - count(item))
	if fits > 0:
		_bag[item.id] = count(item) + fits
		_changed()
	return fits

func remove(item: ItemData, amount := 1) -> bool:
	if count(item) < amount:
		return false
	_bag[item.id] = count(item) - amount
	_changed()
	return true

# Bag -> home chest: `amount` of it, or all of it (-1)
func store(item: ItemData, amount := -1) -> void:
	var moving := count(item) if amount < 0 else mini(amount, count(item))
	_stash[item.id] = stashed(item) + moving
	_bag[item.id] = count(item) - moving
	_changed()

# Home chest -> bag: `amount` of it, or as many as fit (-1); never past the carry limit
func take(item: ItemData, amount := -1) -> void:
	var fits := mini(stashed(item), carry_limit() - count(item))
	var moving := fits if amount < 0 else mini(amount, fits)
	_stash[item.id] = stashed(item) - moving
	_bag[item.id] = count(item) + moving
	_changed()

func store_all() -> void:
	for item in held():
		_stash[item.id] = stashed(item) + count(item)
		_bag[item.id] = 0
	_changed()

func load_saved() -> void:
	_bag.clear()
	_stash.clear()
	var file := ConfigFile.new()
	if file.load(save_path) == OK:
		_read(file, "items", _bag)  # saves from before the home chest
		_read(file, "bag", _bag)
		_read(file, "stash", _stash)
	changed.emit()

func _read(file: ConfigFile, section: String, into: Dictionary) -> void:
	if not file.has_section(section):
		return
	for id in file.get_section_keys(section):
		if _items.has(StringName(id)):
			into[StringName(id)] = int(file.get_value(section, id))

func _changed() -> void:
	var file := ConfigFile.new()
	for id in _bag:
		file.set_value("bag", id, _bag[id])
	for id in _stash:
		file.set_value("stash", id, _stash[id])
	file.save(save_path)
	changed.emit()
