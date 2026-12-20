extends RefCounted

enum Id {
	NONE, DRAGONS, LAST_DANCE, REFORGE, PANDORA, ONES, QUICK_START, PATH,
	ASCENSION, GRAB_BAG, CHARACTERS, DOTS, BAMBOO, WORTH_WAITING,
	TRICK_BAG, STARGAZE, SOLO, OPEN_HAND, HEROIC, GLUTTON, GUIDED_DRAW,
	GROWTH = 21, FORGE, CHEF, COPY, SWAP_CHARACTERS, SWAP_DOTS, SWAP_BAMBOO,
	ORACLE,
	DOUBLE_JOY, TRIPLE_JOY, LINKED_PAIRS,
	ONE_STEP, GRAFT, ABACUS,
	SECOND_THOUGHT, GO_WITH_FLOW, MANY_RIVERS,
	FLOWER_RED, FLOWER_OFFERING, FLOWER_RAIN,
	MIXED_DISH, REACH_ACROSS, BANQUET,
	KONG_GLORY, FOURTH_TILE, FORKED_KONG,
	PROMISE, RECONSIDER, RIGHT_ON_TIME,
	ALARM, TEST_WATERS, EMPTY_CITY,
	FAIR_WIND, THREE_ROADS, NINE_GRID,
	SAVINGS, COMEBACK, WINTER_FRIENDS,
	LIGHT_BRIDGE, MAGPIE_PAIRS, ORPHAN_INN,
	LANTERN_MARKET, DEEP_INK, SOARING_DRAGON,
	WIND_CHIME, DRAGON_SCHOLAR, FOUR_WINDS,
	QUIET_RAIN, MOON_CUP, SNOWBOUND,
	CLEAR_SPRING, LET_GO, FLAWLESS_JADE,
	QUICK_PUNG, JADE_BAIT, LION_PYRAMID,
	FIRST_STRIKE, LAST_STAND, ALL_IN,
	HOST, WELCOME_GUEST, TURNING_SEASONS,
	FISHERMAN, WIND_SCOUT, COURTESY,
	PRACTICE, LINKED_RINGS, TREASURE_ORB,
	STEADY_STEPS, AGED_WINE, MONEY_TREE,
	HOT_STREAK, UPSTREAM, PHOENIX,
	TWIN_BLOSSOMS, SEASON_POUCH, FULL_BLOOM,
	KEEN_EYE, ECLECTIC, STAR_SWAP,
}

enum Tier { SILVER, GOLD, PRISMATIC }

const Catalog = preload("res://game/augments/catalog.gd")
const Spec = preload("res://game/augments/spec.gd")
const Packs = preload("res://game/augments/packs.gd")
const RULES := "res://game/augments/rules.json"

# Insertion order is the gallery order. Numeric IDs in saves never depend on it.
static var CARDS := {}
static var ITEMS := {}
static var SUITS := {}
static var REPLACED_SUITS := {}
static var ids := {}
static var packs := {}
static var signature := ""
static var errors := []
static var _loaded := false
static var official_ids := []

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
	official_ids = CARDS.keys()

# Load once on the main thread, before creating a referee or a background bot.
# A running match never sees a file change halfway through an action.
static func load_mods(root := "") -> void:
	if _loaded:
		return
	_loaded = true
	if root.is_empty():
		root = OS.get_environment("MAHJONG_MODS")
	if root.is_empty():
		root = "user://mods"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(root))
	var result := Packs.discover(root,CARDS)
	packs = result.packs
	errors = result.errors
	for error in errors:
		push_warning("跳过海克斯扩展：" + error)
	if result.cards.is_empty():
		return
	# Include the built-in definitions when mixing catalogs. A standalone
	# official game keeps the old blank signature for backwards compatibility.
	var rules := JSON.stringify(JSON.parse_string(FileAccess.get_file_as_string(RULES)),"",true,true)
	var rows := JSON.stringify(JSON.parse_string(FileAccess.get_file_as_string(Catalog.PATH)),"",true,true)
	signature = ("%d/%s/%s/%s" % [Packs.API,result.signature,rules,rows]).sha256_text()
	for card in result.cards.values():
		register(card.id,card.data,card.spec)

static func register(id: int, card: Dictionary, spec: Dictionary) -> void:
	card.merge(spec)
	if card.has("group"):
		card.tags.append(card.group)
		card.conflicts.append(card.group)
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

static func _conflict(a: Dictionary, b: Dictionary) -> bool:
	for tag in a.tags:
		if b.conflicts.has(tag): return true
	for tag in b.tags:
		if a.conflicts.has(tag): return true
	return false

static func can_add(owned: Array, candidate: int, character := {}) -> bool:
	if candidate in owned or not CARDS.has(candidate):
		return false
	var extra: Dictionary = CARDS[candidate]
	if not character.is_empty() and _conflict(character,extra):
		return false
	var slots: int = extra.slots
	var locks: int = extra.locks
	var jokers: int = extra.jokers
	var needs_suit: bool = extra.tags.has("pick_suit")
	var removed: int = int(extra.traits.has("replace_suit"))
	for id in owned:
		var card: Dictionary = CARDS[id]
		if (extra.traits.has("reorder") and Spec.draw_conflict(extra.traits,card.traits)) or (card.traits.has("reorder") and Spec.draw_conflict(card.traits,extra.traits)):
			return false
		needs_suit = needs_suit or card.tags.has("pick_suit")
		removed += int(card.traits.has("replace_suit"))
		slots += card.slots
		locks += card.locks
		jokers += card.jokers
		if _conflict(card,extra): return false
	return slots <= 13 and locks <= 10 and jokers <= Spec.MAX_GIFT_JOKERS and (not needs_suit or removed < 3)
