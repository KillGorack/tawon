class_name ShopData
extends Resource
## The home shop: what it sells and how often it restocks (real time, also while the game is closed).
## Bought with the coins and gems in the home chest and carried (Inventory.buy). It also has a few Stock body
## parts with weak rolls, new each restock (Inventory.buy_part), and buys things back (Inventory.sell):
## an item for its sell_price, a body part by its grade.

@export var entries: Array[ShopEntry] = []
@export var restock_minutes := 10.0
@export var change: Array[ItemData] = []  # the coins it gives change (and pays for what it buys) in
@export var part_count := 3  # Stock body parts for sale each restock, item level the deepest depth reached
@export var part_price := 60  # what one of them costs
@export var blind_price := 140  # No Returns: one unseen body part of the kind picked (Inventory.buy_blind)
@export var part_sell_prices: Array[int] = [15, 40, 150]  # what it pays for a body part, by grade (Stock, Tuned, Bespoke); a shattered one as Stock
