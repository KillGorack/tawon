class_name ShopData
extends Resource
## The home shop: what it sells and how often it restocks (real time, also while the game is closed).
## Bought with the coins in the home chest and carried (Inventory.buy). It buys things back (Inventory.sell):
## an item for its sell_price, a body part by its grade.

@export var entries: Array[ShopEntry] = []
@export var restock_minutes := 10.0
@export var change: Array[ItemData] = []  # the coins it gives change (and pays for what it buys) in
@export var blind_price := 140  # No Returns: one unseen body part of the kind picked, at depth 1 (Inventory.blind_price)
@export var blind_price_top := 30000  # rising evenly with the deepest depth reached to this at blind_price_depth, then staying
@export var blind_price_depth := 150
@export var part_sell_prices: Array[int] = [15, 40, 150, 500]  # what it pays for a body part, by grade (Stock, Tuned, Bespoke); a shattered one as Stock
