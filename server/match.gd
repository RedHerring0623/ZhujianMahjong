extends RefCounted

const Round = preload("res://game/round.gd")
const Cards = preload("res://game/augments.gd")
const FIELDS := ["hands","melds","rivers","flowers","wall","scores","opening_scores","dealer","number",
	"turn","phase","drawn","offered","rob_kong","kong_draw","opening_draw","winner","winning_tile",
	"wildcard","winning_score","result","payment","last_play","last_river_seat","powers","opening_queue",
	"effect_seat","meld_discard","multiplayer_names","double_draws","offered_pair","supplement_for_pair"]
var game := Round.new()
var stage := "draft"
var offers := []
var picked := [-1,-1,-1,-1]
var replies := {}
var divisions := {}
var carried := [[],[],[],[]]
var history := []

func start(names: Array) -> void:
	game.multiplayer_names = names
	game.rng.randomize()
	draft()

func draft() -> void:
	stage = "draft"
	offers.clear()
	picked.fill(-1)
	replies.clear()
	for seat in range(4):
		var deck := Cards.CARDS.keys()
		var three := []
		for i in range(3):
			three.append(deck.pop_at(game.rng.randi_range(0, deck.size()-1)))
		offers.append(three)

# Only the server writes and reads this checkpoint. Keep integers (including RNG state) lossless.
func save() -> String:
	var fields := {}
	for key in FIELDS:
		fields[key] = game.get(key)
	return Marshalls.variant_to_base64([fields, game.rng.state, stage, offers, picked, replies, divisions, carried, history])

func restore(data: String) -> void:
	var saved: Array = Marshalls.base64_to_variant(data)
	for key in FIELDS:
		if saved[0].has(key):
			game.set(key, saved[0][key])
	for power in game.powers:
		if not power.has("bonus"):
			power.bonus = 0
	game.rng.state = saved[1]
	stage = saved[2]
	offers = saved[3]
	picked = saved[4]
	replies = saved[5]
	divisions = saved[6]
	carried = saved[7]
	history = saved[8]

func carry_options(seat: int) -> Array:
	if game.powers[seat].augment != Cards.Id.PATH:
		return []
	var pool: Array = game.hands[seat].duplicate()
	for meld in game.melds[seat]:
		pool.append_array(meld.tiles)
	return pool

func move(seat: int, cmd: Dictionary) -> bool:
	var op: String = cmd.op
	var value := int(cmd.get("value", -1))
	var extra := int(cmd.get("extra", -1))
	var tiles := []
	for item in cmd.get("tiles", []):
		tiles.append(int(item))
	if stage == "draft":
		if op != "pick" or picked[seat] != -1 or not offers[seat].has(value):
			return false
		picked[seat] = value
		if not picked.has(-1):
			for i in range(4):
				game.powers[i].augment = picked[i]
			game._deal_four(carried)
			carried = [[],[],[],[]]
			stage = "play"
		return true
	if stage == "between":
		var pool := carry_options(seat)
		if op != "next" or replies.has(seat) or (not tiles.is_empty() and (tiles.size()!=5 or not game._contains_tiles(pool,tiles))):
			return false
		carried[seat] = tiles
		replies[seat] = true
		if replies.size() == 4:
			draft()
		return true
	if stage != "play":
		return false
	if op == "bench":
		return game.set_bench(value,extra,seat)
	if game.phase == Round.Phase.CLAIM:
		var choices := game.claims(seat)
		if op != "claim" or choices.is_empty() or replies.has(seat) or value < -1 or value >= choices.size():
			return false
		if extra != -1 and (value < 0 or choices[value].kind != "win" or extra < 0 or extra >= game.wildcard_win_options(seat, choices[value].get("tile", game.offered)).size()):
			return false
		replies[seat] = {} if value == -1 else choices[value]
		divisions[seat] = extra
	elif game.phase in [Round.Phase.REFORGE, Round.Phase.EXCHANGE]:
		if game.effect_seat != seat:
			return false
		match op:
			"reforge": return game.reforge(tiles)
			"swap": return game.exchange_pick(value,extra)
			"finish_exchange": return game.finish_exchange()
			_: return false
	elif game.turn == seat:
		match op:
			"item":
				return game.use_item(value, extra)
			"discard":
				if not game.discard(value,-1,extra==1): return false
			"discard_pair":
				return game.discard_pair(tiles)
			"stargaze":
				return game.confirm_stargaze(tiles)
			"convert":
				return game.convert_to_wildcard(value)
			"win":
				if not game.self_win(value): return false
			"kong":
				var kongs := game.own_kongs()
				if value < 0 or value >= kongs.size() or not game.declare_kong(kongs[value]): return false
			_: return false
	else:
		return false
	return true

# Reuse the same legal replies for both arbitration and the outgoing private views.
func advance(bots: Array = []) -> Dictionary:
	var pending := {}
	if stage != "play":
		return pending
	if game.phase == Round.Phase.CLAIM:
		for seat in range(4):
			if replies.has(seat) or seat == game.turn:
				continue
			if seat in bots:
				replies[seat] = game.bot_claim(seat)
				continue
			var choices := game.claims(seat)
			if not choices.is_empty():
				pending[seat] = choices
		if not pending.is_empty():
			return pending
		game.resolve(replies, divisions)
		replies.clear()
		divisions.clear()
	if game.phase == Round.Phase.FINISHED:
		var delta := []
		for i in range(4):
			delta.append(game.scores[i]-game.opening_scores[i])
		history.append({"winner":game.winner,"result":game.result,"delta":delta,"payment":game.payment,
			"details":game.winning_score.get("details",{}),"tile":game.winning_tile,
			"hand":[] if game.winner < 0 else game.hands[game.winner].duplicate()})
		stage = "finished" if game.number == 3 else "between"
		replies.clear()
	return pending

func bot_command(seat: int) -> Dictionary:
	if stage == "draft" and picked[seat] == -1:
		return {"op":"pick","value":offers[seat][0]}
	if stage == "between" and not replies.has(seat):
		var pool := carry_options(seat)
		return {"op":"next","tiles":pool.slice(0,5) if pool.size() >= 5 else []}
	if stage != "play":
		return {}
	if game.phase in [Round.Phase.REFORGE, Round.Phase.EXCHANGE]:
		if game.effect_seat != seat:
			return {}
		if game.phase == Round.Phase.REFORGE:
			return {"op":"reforge","tiles":game.hands[seat].slice(0,2)}
		return {"op":"swap","value":0} if game.needs_exchange_draw() else {"op":"finish_exchange"}
	if game.turn != seat:
		return {}
	match game.phase:
		Round.Phase.STARGAZE:
			return {"op":"stargaze","tiles":range(game.wall_preview().size())}
		Round.Phase.CONVERT:
			return {"op":"convert","value":game.bot_discard()}
		Round.Phase.DISCARD:
			if game.can_self_win():
				return {"op":"win"}
			if not game.own_kongs().is_empty():
				return {"op":"kong","value":0}
			var card: int = game.powers[seat].augment
			var first := game.bot_discard()
			if Cards.ITEMS.has(card) and game.powers[seat].get("item_wait", 0) == 0 and first != game.wildcard:
				var hand: Array = game.hands[seat]
				var source := hand.find(first)
				if card == Cards.Id.FORGE:
					return {"op":"item","value":source}
				for target in range(hand.size()):
					if hand[target] != first and hand[target] != game.wildcard:
						return {"op":"item","value":source,"extra":target if card == Cards.Id.COPY else int(hand[target])/9}
			if not game.double_draws.is_empty():
				return {"op":"discard_pair","tiles":[first,game.bot_discard(first)]}
			return {"op":"discard","value":first}
	return {}

func view(seat: int, pending: Variant = null) -> Dictionary:
	var g = game
	var v := {"stage":stage,"seat":seat,"number":g.number,"scores":g.scores,"history":history}
	if stage == "draft":
		v.number += 1
		v.offers = offers[seat] if picked[seat] == -1 else []
		v.ready = 4-picked.count(-1)
		return v
	if stage != "play":
		v.ready = replies.size()
		v.confirmed = replies.has(seat)
		v.carry = carry_options(seat) if stage == "between" else []
		return v
	var power: Dictionary = g.powers[seat]
	var choices: Array = []
	if g.phase == Round.Phase.CLAIM and not replies.has(seat):
		choices = g.claims(seat) if pending == null else pending.get(seat, [])
	var actor: int = g.effect_seat if g.phase in [Round.Phase.EXCHANGE, Round.Phase.REFORGE] else g.turn
	var my_discard: bool = actor == seat and g.phase == Round.Phase.DISCARD
	v.merge({"hand":g.hands[seat],"counts":g.hands.map(func(h): return h.size()),"rivers":g.rivers,
		"melds":g.melds,"flowers":g.flowers,"dealer":g.dealer,"wildcard":g.wildcard,"wall":g.wall.size(),
		"last":g.last_play,"turn":g.turn,"actor":actor,"phase":g.phase,"offered":g.offered,
		"drawn":g.drawn if my_discard else -1,"card":power.augment,"locks":power.locked_tiles,
		"meld_discard":g.meld_discard,"bench":power.bench,"pool":power.exchange_pool,
		"needs_draw":actor==seat and g.phase==Round.Phase.EXCHANGE and g.needs_exchange_draw(),
		"claims":choices,"kongs":g.own_kongs() if my_discard else [],"win":my_discard and g.can_self_win()})
	v.item_wait = power.get("item_wait", 0)
	v.recommended = g.recommended_discards(seat) if my_discard else []
	v.bonus = power.bonus
	v.pair = g.double_draws if my_discard else []
	v.supplement_for_pair = my_discard and not v.pair.is_empty() and g.supplement_for_pair
	v.preview = g.wall_preview() if seat == actor else []
	v.revealed = [[], [], [], []]
	for owner in range(4):
		if owner != seat and g.can_see_hand(seat, owner):
			v.revealed[owner] = g.hands[owner]
	v.options = g.wildcard_win_options(seat) if v.win else []
	v.claim_options = {}
	for i in range(choices.size()):
		if choices[i].kind == "win":
			v.claim_options[str(i)] = g.wildcard_win_options(seat, choices[i].get("tile", g.offered))
	return v
