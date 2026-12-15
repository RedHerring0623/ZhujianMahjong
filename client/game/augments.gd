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
# Insertion order is the test gallery order. Saved IDs are independent of position.
static var CARDS := Catalog.official()
const ITEMS := {Id.FORGE:"锻造锤", Id.CHEF:"金铲铲", Id.COPY:"复制器"}
const REPLACED_SUITS := {Id.SWAP_CHARACTERS:0, Id.SWAP_DOTS:1, Id.SWAP_BAMBOO:2}
const SUITS := {Id.CHARACTERS: 0, Id.DOTS: 1, Id.BAMBOO: 2}

static func rule(id: int) -> String:
	return CARDS[id].rule

# A draft must leave enough room in the 13-tile opening hand for every promised gift.
static func can_add(owned: Array, candidate: int) -> bool:
	if candidate in owned:
		return false
	var pool := owned + [candidate]
	if Id.SOLO in pool and (Id.GLUTTON in pool or Id.WORTH_WAITING in pool):
		return false
	var slots := 0
	var gifts := {Id.PATH:5, Id.QUICK_START:3, Id.ONES:3, Id.DRAGONS:4, Id.TRICK_BAG:1}
	for card in pool:
		slots += 5 if SUITS.has(card) else int(gifts.get(card,0))
		if SUITS.has(card) and REPLACED_SUITS.find_key(SUITS[card]) in pool:
			return false
	return slots <= 13

static func opening_tiles(id: int, rng: RandomNumberGenerator, wildcard: int) -> Array:
	match id:
		Id.TRICK_BAG:
			return [wildcard]
		Id.DRAGONS:
			return [31, 33, 32, wildcard]
		Id.ONES:
			return [0, 9, 18]
		Id.QUICK_START:
			var face := rng.randi_range(0, 33)
			return [face, face, face]
	var tiles := []
	if SUITS.has(id):
		var first: int = SUITS[id] * 9
		for i in range(5):
			tiles.append(rng.randi_range(first, first + 8))
	return tiles

static func apply_win_bonus(id: int, score: Dictionary, wall_left: int, hand: Array, melds: Array, earned_bonus := 0) -> void:
	var doubled := id == Id.ASCENSION and wall_left < 20
	var bonus := earned_bonus
	if SUITS.has(id):
		var suit: int = SUITS[id]
		for tile: int in hand:
			bonus += int(tile / 9 == suit)
		for meld in melds:
			for tile: int in meld.tiles:
				bonus += int(tile / 9 == suit)
	if not doubled and bonus == 0:
		return
	var source: String = CARDS[id].title
	if doubled:
		source += " ×2"
	_add_bonus(score, source, score.fan if doubled else bonus)
	for option in score.get("options", []):
		_add_bonus(option, source, option.fan if doubled else bonus)

static func _add_bonus(score: Dictionary, source: String, bonus: int) -> void:
	score.fan += bonus
	score.details[source] = bonus
	score.patterns.append("%s +%d" % [source, bonus])
