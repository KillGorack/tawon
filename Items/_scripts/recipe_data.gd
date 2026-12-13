class_name RecipeData
extends Resource
## A Transmuter recipe (Inventory.transmute): exactly these items in its cells, in any order, become
## `output`. List an item once for each one it takes (three Small Red Potions: three entries).

@export var inputs: Array[ItemData]
@export var output: ItemData
@export var output_count := 1
