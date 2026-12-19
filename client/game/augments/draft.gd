extends RefCounted

# One schedule for the table. Display history, replacements and the queue of
# unshown alternatives are private per seat. Drawing the alternatives up front
# keeps reroll order and network retries from changing the subsequent wall.
const Cards = preload("res://game/augments.gd")
const PATH := "res://game/augments/draft.json"
const TIERS := Cards.Catalog.TIERS
const SLOTS := 3
const OPTIONS := {
	"first":TIERS,
	"silver":["silver_gold","silver_prismatic","gold_gold","gold_prismatic","prismatic_prismatic"],
	"gold":["silver_gold","silver_prismatic","gold_gold","gold_prismatic","prismatic_silver","prismatic_gold","prismatic_prismatic"],
	"prismatic":["silver_gold","silver_prismatic","gold_gold","gold_prismatic","prismatic_gold","prismatic_prismatic"]
}

static func validate(settings: Variant) -> String:
	if not settings is Dictionary or settings.size()!=OPTIONS.size():
		return "需要首选权重和三组后续权重"
	for group in OPTIONS:
		var row = settings.get(group)
		if not row is Dictionary or row.size()!=OPTIONS[group].size():
			return "组合缺失或重复 · "+group
		var total := 0.0
		for key in OPTIONS[group]:
			var value = row.get(key)
			if not (value is int or value is float) or not is_finite(value) or value<0 or value>100:
				return "各项权重需在 0～100 之间"
			total += value
		if total<=0:
			return "每组至少保留一项大于零的权重"
	return ""

static func settings() -> Dictionary:
	var data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var error := validate(data)
	if not error.is_empty():
		push_warning("选卡概率配置无效，暂用等权重分配 · "+error)
		data = {}
		for group in OPTIONS:
			data[group] = {}
			for key in OPTIONS[group]:
				data[group][key] = 1
	return data

static func _weighted(rng: RandomNumberGenerator, group: String, weights: Dictionary) -> String:
	var total := 0.0
	for key in OPTIONS[group]:
		total += weights[key]
	var roll := rng.randf()*total
	var last := ""
	for key in OPTIONS[group]:
		if weights[key]<=0:
			continue
		last = key
		roll -= weights[key]
		if roll<0:
			return key
	return last

static func schedule(rng: RandomNumberGenerator, weights: Dictionary) -> Array:
	var first := _weighted(rng,"first",weights.first)
	var pair := _weighted(rng,first,weights[first]).split("_")
	return [TIERS.find(first),TIERS.find(pair[0]),TIERS.find(pair[1])]

# Older saves contain only the visible offers. Preserve them, even if that
# particular draft predates the same-tier rule, and start tracking from there.
static func initial(g, offers := []) -> Dictionary:
	var seen := []
	for seat in 4:
		var shown: Array = g.cards_for(seat).duplicate()
		if offers.size()==4:
			for card in offers[seat]:
				if not shown.has(card):
					shown.append(card)
		seen.append(shown)
	return {"plan":[],"seen":seen,"reserve":[[],[],[],[]],"spent":[[],[],[],[]],
		"extra":[0,0,0,0],"trades":[{},{},{},{}]}

static func _pool(ids: Array, tier: int, owned: Array, stacked: bool, character := {}) -> Array:
	var pool := []
	for id in ids:
		if Cards.CARDS[id].tier==tier and (not stacked or Cards.can_add(owned,id,character)):
			pool.append(id)
	return pool

static func _queue(rng: RandomNumberGenerator, pool: Array, seen: Array, count := SLOTS*2) -> Array:
	var fresh := []
	var repeats := []
	for id in pool:
		if seen.has(id):
			repeats.append(id)
		else:
			fresh.append(id)
	var queue := []
	for deck in [fresh,repeats]:
		while not deck.is_empty() and queue.size()<count:
			queue.append(deck.pop_at(rng.randi_range(0,deck.size()-1)))
	return queue

static func deal(g, ids: Array, stacked: bool, state: Dictionary) -> Array:
	state.extra = [0,0,0,0]
	if state.plan.is_empty():
		state.plan = schedule(g.rng,settings())
	var round_index := clampi(g.number,0,state.plan.size()-1)
	var tier: int = state.plan[round_index]
	var pools := []
	# A heavily edited catalog can have fewer than four legal cards at a
	# tier. Keep the whole table together, even in that case.
	for candidate in [tier,(tier+1)%3,(tier+2)%3]:
		pools.clear()
		for seat in 4:
			pools.append(_pool(ids,candidate,g.cards_for(seat),stacked,g.character_profile(seat)))
		if pools.all(func(p): return p.size()>SLOTS):
			state.plan[round_index] = candidate
			break
	var offers := []
	for seat in 4:
		var seen: Array = state.seen[seat]
		# acquired is intentionally absent in subsequent round states.
		var bonus_card: int = g.ability(seat,"extra_reroll")
		if stacked and bonus_card and g.powers[seat].abilities.get(bonus_card,{}).get("acquired",-1)==g.number:
			state.extra[seat] = 1
		var queue := _queue(g.rng,pools[seat],seen,SLOTS*2+state.extra[seat])
		var choices := queue.slice(0,SLOTS)
		offers.append(choices)
		state.reserve[seat] = queue.slice(SLOTS)
		state.spent[seat] = []
		for id in choices:
			if not seen.has(id):
				seen.append(id)
	return offers

static func available(state: Dictionary, seat: int, choices: Array) -> Array:
	var result := []
	for slot in choices.size():
		result.append(not state.spent[seat].has(slot) or extra_slot(state,seat,slot))
	return result

static func extra_slot(state: Dictionary, seat: int, slot: int) -> bool:
	return state.get("extra",[0,0,0,0])[seat]>0 and state.spent[seat].count(slot)==1

static func reroll(g, ids: Array, stacked: bool, state: Dictionary, seat: int, choices: Array, slot: int) -> bool:
	if slot<0 or slot>=choices.size() or slot>=SLOTS or not available(state,seat,choices)[slot]:
		return false
	var seen: Array = state.seen[seat]
	var queue: Array = state.reserve[seat]
	if queue.is_empty():
		# Legacy drafts and custom tiers with just four or five legal cards.
		var tier: int = Cards.CARDS[choices[slot]].tier
		var pool := _pool(ids,tier,g.cards_for(seat),stacked,g.character_profile(seat))
		for card in choices:
			pool.erase(card)
		if pool.is_empty():
			return false
		queue = _queue(g.rng,pool,seen)
		state.reserve[seat] = queue
	if extra_slot(state,seat,slot):
		state.extra[seat] -= 1
	var next: int = queue.pop_front()
	choices[slot] = next
	state.spent[seat].append(slot)
	if not seen.has(next):
		seen.append(next)
	return true

# A replacement is optional. Precompute each private set independently of
# the live wall RNG. Only the offers for the selected outgoing card are sent.
static func between(g, ids: Array, state: Dictionary, total: int) -> void:
	if total<=3: return
	if not state.has("trades"): state.trades = [{},{},{},{}]
	for seat in 4:
		if state.trades[seat].get("spent",false): continue
		state.trades[seat] = {}
		var owner: int = g.ability(seat,"redraft")
		if not owner or g.number+1<Cards.trait_for(owner,"redraft").start or g.number>=total: continue
		var cards: Array = g.cards_for(seat)
		var offers := {}
		for i in cards.size():
			var old: int = cards[i]
			if old==owner: continue
			var keep := cards.duplicate()
			keep.erase(old)
			var pool := _pool(ids,Cards.CARDS[old].tier,keep,true,g.character_profile(seat))
			pool = pool.filter(func(id): return id!=old and not Cards.has(id,"extra_reroll") and not Cards.has(id,"redraft"))
			if pool.size()<SLOTS: continue
			var private_rng := RandomNumberGenerator.new()
			private_rng.seed = hash([g.rng.state,g.number,seat,i])
			offers[old] = _queue(private_rng,pool,state.seen[seat],SLOTS)
		if not offers.is_empty():
			state.trades[seat] = {"owner":owner,"target":0,"offers":offers}

static func trade_view(state: Dictionary, seat: int) -> Dictionary:
	var trade: Dictionary = state.get("trades",[{},{},{},{}])[seat]
	if not trade.has("offers"): return {}
	return {"owner":trade.owner,"target":trade.target,
		"choices":trade.offers[trade.target].duplicate() if trade.target else trade.offers.keys()}

static func trade_card(g, state: Dictionary, seat: int, op: String, value: int) -> bool:
	var view := trade_view(state,seat)
	if view.is_empty() or op!=("replace" if view.target else "redraft"): return false
	if value==-1:
		state.trades[seat] = {}
		return true
	if not view.choices.has(value): return false
	var owned: Array = g.augment_pools[seat]
	if not owned.has(view.owner): return false
	if not view.target:
		if value==view.owner or not owned.has(value): return false
		state.trades[seat].target = value
		for id in state.trades[seat].offers[value]:
			if not state.seen[seat].has(id): state.seen[seat].append(id)
		return true
	var old: int = view.target
	var keep := owned.duplicate()
	keep.erase(old)
	if not owned.has(old) or old==view.owner or Cards.CARDS[value].tier!=Cards.CARDS[old].tier or not Cards.can_add(keep,value,g.character_profile(seat)):
		return false
	owned[owned.find(old)] = value
	var p: Dictionary = g.powers[seat]
	p.abilities.erase(old)
	p.item_waits.erase(old)
	if p.augment==old:
		p.item_wait = 0
		p.augment = owned[0]
	state.trades[seat] = {"spent":true,"incoming":value,"round":g.number}
	return true

static func incoming(state: Dictionary, seat: int, round_number: int) -> int:
	var trade: Dictionary = state.get("trades",[{},{},{},{}])[seat]
	return trade.get("incoming",0) if trade.get("round",-1)==round_number else 0
