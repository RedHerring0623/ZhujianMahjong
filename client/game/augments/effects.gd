extends RefCounted

const Cards = preload("res://game/augments.gd")
const Item = preload("res://game/augments/item.gd")

static func _fresh(amount := 0) -> Dictionary:
	return {"match_bonus":amount,"round_bonus":0,"counts":{},"seen":{},"counters":{}}

# Private state lives in the referee checkpoint. The original bonus/bench fields
# stay readable for old saves and for legacy single-card table controls.
static func power(card: int, previous := {}) -> Dictionary:
	var carried := {}
	var total := 0
	for id in previous.get("abilities",{}):
		var amount: int = previous.abilities[id].get("match_bonus",0)
		carried[id] = _fresh(amount)
		var scopes: Dictionary = Cards.CARDS.get(id,{}).get("counters",{})
		for name in previous.abilities[id].get("counters",{}):
			if scopes.get(name) == "match":
				carried[id].counters[name] = previous.abilities[id].counters[name]
		total += amount
	return {"augment":card,"active_draws":0,"dance_finished":false,"dance_can_self_draw":false,
		"exchange_pool":[],"bench":[-1,-1],"locked_tiles":[],"converted_after_pung":false,
		"bonus":total,"abilities":carried,"item_wait":0,"item_waits":{}}

static func restore(power_data: Dictionary, cards: Array) -> void:
	if not power_data.has("bonus"):
		power_data.bonus = 0
	if not power_data.has("abilities"):
		power_data.abilities = {}
		for card in cards:
			var bonus: int = power_data.bonus if Cards.has(card,"add_bonus") else 0
			power_data.abilities[card] = _fresh()
			power_data.abilities[card].round_bonus = bonus
	for state in power_data.abilities.values():
		state.merge({"seen":{},"counters":{}})
	# Early versions stored a spent spatula as -1 instead of a cooldown.
	if Cards.item_kind(power_data.augment) == "suit" and power_data.get("item_wait",0) < 0:
		power_data.item_wait = Cards.trait_for(power_data.augment,"item").cooldown
	for id in power_data.get("item_waits",{}):
		if Cards.item_kind(id) == "suit" and power_data.item_waits[id] < 0:
			power_data.item_waits[id] = Cards.trait_for(id,"item").cooldown

static func bonus_for(p: Dictionary, card: int) -> int:
	if not Cards.has(card,"add_bonus"):
		return 0
	var state: Dictionary = p.get("abilities",{}).get(card,{})
	return int(p.get("bonus",0)) if state.is_empty() else state.round_bonus+state.match_bonus

static func counter(p: Dictionary, card: int, name: String) -> int:
	return p.get("abilities",{}).get(card,{}).get("counters",{}).get(name,0)

static func _state(p: Dictionary, card: int) -> Dictionary:
	if not p.abilities.has(card):
		p.abilities[card] = _fresh()
	return p.abilities[card]

static func spent(p: Dictionary, card: int, e: Dictionary) -> int:
	return p.get("abilities",{}).get(card,{}).get("counts",{}).get(e.index,0)

# Availability is queried by bots, the UI and the referee. Only a confirmed
# action consumes its resources. Negative status values are never saved as waits.
static func item_status(g, seat: int, card: int, wait: int) -> int:
	var item := Cards.trait_for(card,"item")
	if item.is_empty():
		return wait
	var p: Dictionary = g.powers[seat]
	if item.has("limit") and spent(p,card,item) >= item.limit:
		return -1
	if wait > 0:
		return wait
	if not matches(g,seat,item.get("if",{}),{},card):
		return -2
	if item.kind == "echo" and Item.last(g.rivers[seat]) in [-1,g.wildcard]:
		return -2
	for name in item.get("cost",{}):
		if counter(p,card,name) < item.cost[name]:
			return -2
	return wait

static func consume(p: Dictionary, card: int, effect: Dictionary) -> void:
	var state := _state(p,card)
	if effect.has("limit"):
		state.counts[effect.index] = spent(p,card,effect)+1
	for name in effect.get("cost",{}):
		state.counters[name] -= int(effect.cost[name])

static func progress(g, seat: int) -> Dictionary:
	return progress_for(g.cards_for(seat),g.powers[seat])

# Older official servers sent bonus and active_draws on the private board.
# Reuse the same presentation for those snapshots without exposing other seats.
static func progress_for(owned, p: Dictionary) -> Dictionary:
	var result := {}
	for id in owned:
		if not Cards.CARDS.has(id):
			continue
		var lines := PackedStringArray()
		if Cards.has(id,"final_exchange"):
			lines.append("已停摸" if p.get("dance_finished",false) else "%s %d / %d 摸" % [Cards.CARDS[id].title,p.get("active_draws",0),Cards.trait_for(id,"final_exchange").draw])
		if Cards.has(id,"add_bonus"):
			lines.append("累计 +%d 番" % bonus_for(p,id))
		for name in Cards.CARDS[id].counters:
			lines.append("%s %d" % [name,counter(p,id,name)])
		var chow := Cards.trait_for(id,"chow_from")
		if chow.has("limit"):
			lines.append("跨位吃牌剩 %d 次" % (chow.limit-spent(p,id,chow)))
		if not lines.is_empty():
			result[str(id)] = " · ".join(lines)
	return result

static func opening(g, carried: Array, gifts: Array, events: Array) -> void:
	for seat in range(4):
		var p: Dictionary = g.powers[seat]
		for card in g.cards_for(seat):
			if not p.abilities.has(card):
				p.abilities[card] = _fresh()
				_run(g,seat,card,"on_acquire",{})
			_run(g,seat,card,"on_round_start",{})
			var generated := []
			if Cards.has(card,"carry"):
				generated.append_array(carried[seat])
			for e in Cards.hooks(card,"on_opening"):
				if not matches(g,seat,e.get("if",{}),{},card):
					continue
				var group := []
				match e.action:
					"give_tiles":
						for tile in e.tiles:
							group.append(g.wildcard if tile is String else int(tile))
					"give_set":
						var face: int = g.rng.randi_range(0,33)
						for i in e.count:
							group.append(face)
					"give_pairs":
						var faces := range(34)
						for i in e.count:
							var face: int = faces.pop_at(g.rng.randi_range(0,faces.size()-1))
							group.append_array([face,face])
					"give_suit":
						var first: int = e.suit*9
						for i in e.count:
							group.append(g.rng.randi_range(first,first+8))
						if e.get("lock",false):
							p.locked_tiles.append_array(group)
				gifts[seat].append_array(group)
				generated.append_array(group)
			if not generated.is_empty():
				events[seat].append([card,[],generated])
			for e in Cards.hooks(card,"after_deal"):
				if e.action in ["exchange","reforge"]:
					g.opening_queue.append([seat,card])

static func matches(g, seat: int, conditions: Dictionary, info: Dictionary, card: int) -> bool:
	for key in conditions:
		var value = conditions[key]
		match key:
			"counter_gte","counter_lt":
				for name in value:
					if (counter(g.powers[seat],card,name) >= value[name]) != (key=="counter_gte"):
						return false
			"own_item":
				if (info.item_card == card) != value: return false
			"wall_lt":
				if info.get("wall",g.wall.size()) >= value: return false
			"wall_gte":
				if info.get("wall",g.wall.size()) < value: return false
			"draw_gte":
				if g.powers[seat].active_draws < value: return false
			"round_gte":
				if g.number < value: return false
			"flower_gte":
				if g.flowers[seat].size() < value: return false
			"dealer":
				if (g.dealer == seat) != value: return false
			"listening":
				if g.listening(seat) != value: return false
			"winner":
				if (g.winner == seat) != value: return false
			"draw_game":
				if (g.winner < 0) != value: return false
			"tile_suit":
				if int(info.get("tile",-9))/9 != int(value): return false
			"tile_rank":
				if info.tile >= 27 or int(info.tile)%9+1 != int(value): return false
			"is_wildcard":
				if (info.tile == g.wildcard) != value: return false
			_:
				if info.get(key) != value: return false
	return true

# Called only after the action was accepted. Query hooks (win, availability,
# recommendations and visibility) are pure and never spend a charge or draw RNG.
static func emit(g, seat: int, event: String, info := {}) -> void:
	for card in g.cards_for(seat):
		_run(g,seat,card,event,info)

static func others(g, seat: int, event: String, info := {}) -> void:
	info.source = seat
	for other in range(4):
		if other != seat:
			emit(g,other,event,info)

static func flower(g, seat: int) -> void:
	emit(g,seat,"on_flower")
	others(g,seat,"on_other_flower")

static func _run(g, seat: int, card: int, event: String, info: Dictionary) -> void:
	for e in Cards.hooks(card,event):
		if e.action not in ["add_bonus","add_counter","random_wildcard"]:
			continue
		if e.get("per_tile",false):
			for tile in info.tiles:
				var copy := info.duplicate()
				copy.tile = tile
				_trigger(g,seat,card,e,copy)
		else:
			_trigger(g,seat,card,e,info)

static func _new_value(state: Dictionary, e: Dictionary, info: Dictionary) -> bool:
	var key = info.get(e.distinct)
	match e.distinct:
		"rank":
			if info.tile >= 27: return false
			key = int(info.tile)%9+1
		"suit":
			key = int(info.tile)/9
	if not state.seen.has(e.index):
		state.seen[e.index] = {}
	if state.seen[e.index].has(key):
		return false
	state.seen[e.index][key] = true
	return true

static func _trigger(g, seat: int, card: int, e: Dictionary, info: Dictionary) -> void:
	if not matches(g,seat,e.get("if",{}),info,card):
		return
	var p: Dictionary = g.powers[seat]
	var state := _state(p,card)
	if e.has("distinct") and not _new_value(state,e,info):
		return
	var count: int = state.counts.get(e.index,0)+1
	state.counts[e.index] = count
	var every: int = e.get("every",1)
	if count % every == 0 and count/every <= e.get("limit",1000000):
		match e.action:
			"add_counter":
				var value: int = int(info.tile)%9+1 if e.value is String else e.value
				var old := counter(p,card,e.name)
				state.counters[e.name] = old+clampi(value,0,maxi(0,e.get("max",1000)-old))
			"add_bonus":
				var value: int = int(info.tile)%9+1 if e.value is String else e.value
				value = clampi(value,0,maxi(0,e.get("max",10000)-bonus_for(p,card)))
				var key := "match_bonus" if e.get("scope") == "match" else "round_bonus"
				state[key] += value
				p.bonus += value
			"random_wildcard":
				var hand: Array = g.hands[seat]
				if hand.is_empty() or (g.listening(seat) and e.on != "on_discard_claimed"):
					return
				var index: int = g.rng.randi_range(0,hand.size()-1)
				var before: int = hand[index]
				g._replace_hand_tile(seat,index,g.wildcard)
				hand.sort()
				g.augment_triggered.emit(seat,card,Cards.CARDS[card].title+" · 化为癞子",[before],[g.wildcard])

static func discard(g, tiles: Array, declared: bool) -> void:
	var info := {"tiles":tiles,"tile":tiles[0]}
	if declared:
		emit(g,g.turn,"on_listen",info)
		others(g,g.turn,"on_other_listen")
	emit(g,g.turn,"on_discard",info)
	others(g,g.turn,"on_other_discard",info)
	for card in g.cards_for(g.turn):
		var wait: int = g.item_wait(g.turn,card)
		if wait > 0:
			g._set_item_wait(g.turn,card,maxi(0,wait-tiles.size()))

static func meld(g, seat: int, data: Dictionary) -> void:
	var face: int = g.offered if data.kind == "chow" else data.tiles[0]
	var info := {"tile":face,"meld_kind":data.kind,"source":g.turn}
	if data.kind == "chow" and posmod(seat-g.turn,4) != 1:
		var card: int = g.ability(seat,"chow_from")
		if card: consume(g.powers[seat],card,Cards.trait_for(card,"chow_from"))
	emit(g,seat,"on_meld",info)
	emit(g,seat,"on_"+data.kind if data.kind in ["chow","pung"] else "on_kong",info)
	others(g,seat,"on_other_meld",{"meld_kind":data.kind})

static func finish(g) -> void:
	for seat in range(4):
		emit(g,seat,"on_round_end")
	g.hand_finished.emit()

# First account for every additive effect, then apply multipliers to every
# division independently. Probing a win never changes player state.
static func score(g, seat: int, result: Dictionary, hand: Array, win: int, self_draw: bool, wall: int) -> void:
	var info := {"wall":wall,"self_draw":self_draw,"tile":win,"kong_draw":self_draw and g.kong_draw,
		"rob_kong":not self_draw and g.rob_kong}
	var multipliers := []
	for card in g.cards_for(seat):
		var amount := bonus_for(g.powers[seat],card)
		var title: String = Cards.CARDS[card].title
		for e in Cards.hooks(card,"on_win"):
			if not matches(g,seat,e.get("if",{}),info,card):
				continue
			match e.action:
				"multiply_fan":
					multipliers.append([title,e.value])
				"add_fan":
					amount += e.value
				"counter_fan":
					amount += counter(g.powers[seat],card,e.name)*e.value
				"suit_fan":
					for face: int in hand:
						if face/9 == e.suit: amount += e.value
					for group in g.melds[seat]:
						for face: int in group.tiles:
							if face/9 == e.suit: amount += e.value
		if amount > 0:
			_apply(result,title,amount,1)
	for multiplier in multipliers:
		_apply(result,"%s ×%d" % multiplier,0,multiplier[1])

static func _apply(result: Dictionary, source: String, bonus: int, factor: int) -> void:
	for option in [result]+result.get("options",[]):
		var value: int = bonus+option.fan*(factor-1)
		option.fan += value
		option.details[source] = option.details.get(source,0)+value
		option.patterns.append("%s +%d" % [source,value])
