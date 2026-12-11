class_name ShopData
extends Resource
## The home shop: what it sells and how often it restocks (real time, also while the game is closed).
## Bought with the coins and gems in the home chest and carried (Inventory.buy).

@export var entries: Array[ShopEntry] = []
@export var restock_minutes := 10.0
@export var change: Array[ItemData] = []  # the coins it gives change in
