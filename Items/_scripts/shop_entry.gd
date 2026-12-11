class_name ShopEntry
extends Resource
## One thing the home shop sells (Items/shop/shop.tres).

@export var item: ItemData
@export var price := 1         # in coin value (ItemData.value)
@export var stock := 1         # how many until the shop restocks
@export var unlock_depth := 1  # sold once the player has reached this depth
