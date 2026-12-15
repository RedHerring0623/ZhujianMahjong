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
	return {"plan":[],"seen":seen,"reserve":[[],[],[],[]],"spent":[[],[],[],[]]}

static func _pool(ids: Array, tier: int, owned: Array, stacked: bool) -> Array:
	var pool := []
	for id in ids:
		if Cards.CARDS[id].tier==tier and (not stacked or Cards.can_add(owned,id)):
			pool.append(id)
	return pool

static func _queue(rng: RandomNumberGenerator, pool: Array, seen: Array) -> Array:
	var fresh := []
	var repeats := []
	for id in pool:
		if seen.has(id):
			repeats.append(id)
		else:
			fresh.append(id)
	var queue := []
	for deck in [fresh,repeats]:
		while not deck.is_empty() and queue.size()<SLOTS*2:
			queue.append(deck.pop_at(rng.randi_range(0,deck.size()-1)))
	return queue

static func deal(g, ids: Array, stacked: bool, state: Dictionary) -> Array:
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
			pools.append(_pool(ids,candidate,g.cards_for(seat),stacked))
		if pools.all(func(p): return p.size()>SLOTS):
			state.plan[round_index] = candidate
			break
	var offers := []
	for seat in 4:
		var seen: Array = state.seen[seat]
		var queue := _queue(g.rng,pools[seat],seen)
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
		result.append(not state.spent[seat].has(slot))
	return result

static func reroll(g, ids: Array, stacked: bool, state: Dictionary, seat: int, choices: Array, slot: int) -> bool:
	if slot<0 or slot>=choices.size() or slot>=SLOTS or state.spent[seat].has(slot):
		return false
	var seen: Array = state.seen[seat]
	var queue: Array = state.reserve[seat]
	if queue.is_empty():
		# Legacy drafts and custom tiers with just four or five legal cards.
		var tier: int = Cards.CARDS[choices[slot]].tier
		var pool := _pool(ids,tier,g.cards_for(seat),stacked)
		for card in choices:
			pool.erase(card)
		if pool.is_empty():
			return false
		queue = _queue(g.rng,pool,seen)
	var next: int = queue.pop_front()
	choices[slot] = next
	state.spent[seat].append(slot)
	if not seen.has(next):
		seen.append(next)
	return true
