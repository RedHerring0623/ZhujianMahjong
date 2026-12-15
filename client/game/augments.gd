extends RefCounted

enum Id {
	NONE, DRAGONS, LAST_DANCE, REFORGE, PANDORA, ONES, QUICK_START, PATH,
	ASCENSION, GRAB_BAG, CHARACTERS, DOTS, BAMBOO, WORTH_WAITING,
	TRICK_BAG, STARGAZE, SOLO, OPEN_HAND, HEROIC, GLUTTON, GUIDED_DRAW,
	GROWTH = 21, FORGE, CHEF, COPY, SWAP_CHARACTERS, SWAP_DOTS, SWAP_BAMBOO,
	ORACLE,
}

enum Tier { SILVER, GOLD, PRISMATIC }

const Catalog = preload("res://game/augments/catalog.gd")
const Spec = preload("res://game/augments/spec.gd")
const RULES := "res://game/augments/rules.json"

# Insertion order is the gallery order. Numeric IDs in saves never depend on it.
static var CARDS := {}
static var ITEMS := {}
static var SUITS := {}
static var REPLACED_SUITS := {}
static var ids := {}

static func _static_init() -> void:
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RULES))
	var catalog := Catalog.official()
	for id in catalog:
		var card: Dictionary = catalog[id]
		var key: String = card.key.trim_prefix("official:")
		var spec := Spec.compile_rules(rules.get(key))
		if spec.has("error") or Id.get(key.to_upper(),-1) != id:
			push_error("内置海克斯 %s：%s" % [key,spec.get("error","编号不一致")])
			continue
		register(id,card,spec)

static func register(id: int, card: Dictionary, spec: Dictionary) -> void:
	card.merge(spec)
	CARDS[id] = card
	ids[card.key] = id
	if has(id,"item"):
		ITEMS[id] = trait_for(id,"item").name
	if has(id,"replace_suit"):
		REPLACED_SUITS[id] = trait_for(id,"replace_suit").suit
	if trait_for(id,"give_suit").get("lock",false):
		SUITS[id] = trait_for(id,"give_suit").suit

static func rule(id: int) -> String:
	return CARDS[id].rule

static func has(id: int, action: String) -> bool:
	return CARDS.has(id) and CARDS[id].traits.has(action)

static func trait_for(id: int, action: String) -> Dictionary:
	return CARDS[id].traits[action] if has(id,action) else {}

static func find(owned, action: String) -> int:
	for id in owned:
		if has(int(id),action):
			return int(id)
	return Id.NONE

static func hooks(id: int, event: String) -> Array:
	return CARDS[id].hooks.get(event,[]) if CARDS.has(id) else []

static func item_kind(id: int) -> String:
	return trait_for(id,"item").get("kind","")

static func title_for(owned, action: String, fallback := "") -> String:
	var id := find(owned,action)
	return CARDS[id].title if id else fallback

static func can_add(owned: Array, candidate: int) -> bool:
	if candidate in owned or not CARDS.has(candidate):
		return false
	var extra: Dictionary = CARDS[candidate]
	var slots: int = extra.slots
	var locks: int = extra.locks
	for id in owned:
		var card: Dictionary = CARDS[id]
		slots += card.slots
		locks += card.locks
		for tag in card.tags:
			if extra.conflicts.has(tag):
				return false
		for tag in extra.tags:
			if card.conflicts.has(tag):
				return false
	return slots <= 13 and locks <= 10
