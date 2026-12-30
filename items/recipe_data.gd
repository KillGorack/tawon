class_name RecipeData
extends Resource
## A Transmuter recipe (Inventory.transmute): exactly these items in its cells, in any order, become
## `output`. List an item once for each one it takes (three Small Red Potions: three entries).

@export var inputs: Array[ItemData]
@export var output: ItemData  # empty for a recipe that changes a part instead
@export var output_count := 1
@export var empties_sockets := false  # also takes one body part with gems in it: its gems are destroyed,
                                      # it stays in its cell (Inventory.transmute)
