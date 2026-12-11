extends RefCounted

enum Id {
	NONE, DRAGONS, LAST_DANCE, REFORGE, PANDORA, ONES, QUICK_START, PATH,
	ASCENSION, GRAB_BAG, CHARACTERS, DOTS, BAMBOO, WORTH_WAITING,
	TRICK_BAG, STARGAZE, SOLO, OPEN_HAND, HEROIC, GLUTTON, GUIDED_DRAW,
	GROWTH = 21, FORGE, CHEF, COPY, SWAP_CHARACTERS, SWAP_DOTS, SWAP_BAMBOO,
	ORACLE,
}

enum Tier { SILVER, GOLD, PRISMATIC }

# Card order is also the order in the test selector.
const CARDS := {
	Id.DRAGONS: {"tier":Tier.PRISMATIC, "title":"大三元！", "rule":"起手自带中、发、白和本局癞子，各占一个起手位。", "color":Color("#ffbc85")},
	Id.LAST_DANCE: {"tier":Tier.GOLD, "title":"最后一舞", "rule":"第八次主动摸牌时展开最多二十张。拖一张进手牌，再自由拖换，可自摸。此后跳过主动摸牌，仍可应牌。", "color":Color("#adbeff")},
	Id.REFORGE: {"tier":Tier.SILVER, "title":"变形重组器", "rule":"起手发牌后，可将最多七张手牌拖入变形区，各自随机变成一张其他的牌。每盘一次。", "color":Color("#f3cf7b")},
	Id.PANDORA: {"tier":Tier.PRISMATIC, "title":"潘朵拉的备战席", "rule":"手牌可拖入备战席，也可拖回。每次主动摸牌前，留在栏内的牌各变一次，照常参与吃碰杠胡。", "color":Color("#86e0cc")},
	Id.ONES: {"tier":Tier.SILVER, "title":"别再错过", "rule":"每盘起手自带一万、一筒、一条各一张。", "color":Color("#e5cf86")},
	Id.QUICK_START: {"tier":Tier.SILVER, "title":"快速启动", "rule":"每盘起手自带三张相同的随机基础牌，作为手牌。", "color":Color("#eda383")},
	Id.PATH: {"tier":Tier.GOLD, "title":"路径依赖", "rule":"每盘结算后，可从自己的手牌和副露中选五张，带入下一盘起手。", "color":Color("#9fdaba")},
	Id.ASCENSION: {"tier":Tier.GOLD, "title":"飞升", "rule":"牌墙余张少于二十时胡牌，本次总番数翻倍。", "color":Color("#f3cf7b")},
	Id.GRAB_BAG: {"tier":Tier.GOLD, "title":"大百宝袋", "rule":"发牌后，换牌区生成三张随机数牌和两张随机字牌，可与手牌等量交换。", "color":Color("#ccafea")},
	Id.CHARACTERS: {"tier":Tier.GOLD, "title":"这是“万”！", "rule":"", "color":Color("#ffbc85")},
	Id.DOTS: {"tier":Tier.GOLD, "title":"这是“筒”！", "rule":"", "color":Color("#adbeff")},
	Id.BAMBOO: {"tier":Tier.GOLD, "title":"这是“条”！", "rule":"", "color":Color("#86e0cc")},
	Id.WORTH_WAITING: {"tier":Tier.GOLD, "title":"值得等待", "rule":"每盘第一次碰牌后，点击一张手牌，将它变为本局癞子，然后出牌。", "color":Color("#f3cf7b")},
	Id.TRICK_BAG: {"tier":Tier.PRISMATIC, "title":"老千百宝袋", "rule":"起手自带一张癞子。你的弃牌被人吃、碰或明杠后，随机一张手牌变为本局癞子。", "color":Color("#f3cf7b")},
	Id.STARGAZE: {"tier":Tier.GOLD, "title":"观星", "rule":"每次主动摸牌前，可以将牌墙顶最多五张按接下来的摸牌顺序重新排列。", "color":Color("#adbeff")},
	Id.SOLO: {"tier":Tier.PRISMATIC, "title":"独自升级", "rule":"只能自摸，可暗杠。每打出一张牌累计 10 番，胡牌时一并结算。", "color":Color("#ffbc85")},
	Id.OPEN_HAND: {"tier":Tier.SILVER, "title":"明牌", "rule":"你能看到其余三家的手牌，他们也能看到你的手牌。", "color":Color("#9fdaba")},
	Id.HEROIC: {"tier":Tier.PRISMATIC, "title":"英姿", "rule":"主动摸牌时连摸两张，可分别试胡。否则选两张手牌一起打出，两张均可被应牌。", "color":Color("#86e0cc")},
	Id.GLUTTON: {"tier":Tier.GOLD, "title":"暴食", "rule":"每次成功吃牌，累计所吃弃牌点数的番数，胡牌时一并结算。", "color":Color("#eda383")},
	Id.GUIDED_DRAW: {"tier":Tier.PRISMATIC, "title":"幸运手套", "rule":"你的摸牌变得更幸运", "color":Color("#9fdaba")},
	Id.ORACLE: {"tier":Tier.GOLD, "title":"请神上身", "rule":"为你标记出最佳弃牌", "color":Color("#c5b6fb")},
	Id.GROWTH: {"tier":Tier.PRISMATIC, "title":"爆炸式增长", "rule":"前四次主动摸牌必得手牌中最多的一类。并列时均可摸入，墙内该类已尽则额外生成。", "color":Color("#ecc478")},
	Id.FORGE: {"tier":Tier.GOLD, "title":"便携锻炉", "rule":"出牌前用锤子将一张手牌变成癞子。每打出八张牌可再次使用。", "color":Color("#ecc478")},
	Id.CHEF: {"tier":Tier.SILVER, "title":"厨神阿福", "rule":"金铲铲将一张手牌随机变为指定类别（万、筒、条、字）的一张其他非癞子牌。每次使用后，自己再打出四张牌即可再次使用。", "color":Color("#ecc478")},
	Id.COPY: {"tier":Tier.GOLD, "title":"妮蔻之助", "rule":"先选要改变的牌，再选要复制的手牌。两张都不能是癞子。每打出六张牌可再次使用。", "color":Color("#ecc478")},
	Id.SWAP_CHARACTERS: {"tier":Tier.SILVER, "title":"置换“万”", "rule":"起手和之后摸到的万牌都会变成其他类别的随机基础牌，结果不会是癞子。", "color":Color("#ecc478")},
	Id.SWAP_DOTS: {"tier":Tier.SILVER, "title":"置换“筒”", "rule":"起手和之后摸到的筒牌都会变成其他类别的随机基础牌，结果不会是癞子。", "color":Color("#ecc478")},
	Id.SWAP_BAMBOO: {"tier":Tier.SILVER, "title":"置换“条”", "rule":"起手和之后摸到的条牌都会变成其他类别的随机基础牌，结果不会是癞子。", "color":Color("#ecc478")},
}
const ITEMS := {Id.FORGE:"锻造锤", Id.CHEF:"金铲铲", Id.COPY:"复制器"}
const REPLACED_SUITS := {Id.SWAP_CHARACTERS:0, Id.SWAP_DOTS:1, Id.SWAP_BAMBOO:2}
const SUITS := {Id.CHARACTERS: 0, Id.DOTS: 1, Id.BAMBOO: 2}
const Tiles = preload("res://game/tiles.gd")

static func rule(id: int) -> String:
	if SUITS.has(id):
		var suit: String = Tiles.SUITS[SUITS[id]]
		return "起手获得五张锁定的%s牌。可用于吃碰杠，也可在吃碰杠后打出。胡牌时每张%s牌加一番（含副露）。" % [suit, suit]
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
