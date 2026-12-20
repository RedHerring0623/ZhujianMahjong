extends RefCounted

# Score compiled effects, never card identities or the unshown reroll queue.
const Cards = preload("res://game/augments.gd")
const Characters = preload("res://game/characters.gd")
const Tiles = preload("res://game/tiles.gd")

static func _uses(owned: Array, event: String) -> bool:
	return owned.any(func(id): return not Cards.hooks(id,event).is_empty())

static func _item(rule: Dictionary, owned: Array) -> float:
	var modes: Array = rule.get("modes",[rule.kind])
	var benefit := 0.0
	for mode in modes:
		var weight := 5.0
		match mode:
			"wildcard": weight = 24.0
			"copy","choose","within","sequence","river": weight = 15.0
			"shift","make_pair","make_pung","balance","orphan": weight = 10.0
			"resuit","swap","river_ends","to_suit": weight = 8.0
		benefit = maxf(benefit,weight)
	var repeats := minf(rule.get("limit",5),1.0+5.0/maxi(1,rule.cooldown))
	var reliable := 0.65 if rule.has("cost") or rule.has("mode_cost") or rule.has("if") else 1.0
	if rule.get("replay",false) and not _uses(owned,"on_item"): reliable *= 0.8
	return benefit*reliable*(0.8+0.2*repeats)+modes.size()-1

static func _rating(id: int, owned: Array, hero: int, remaining: int) -> float:
	var card: Dictionary = Cards.CARDS[id]
	var synergy := 4.0 if Characters.likes(hero,card) else 0.0
	var weight := 0.0
	var own_item := Cards.find(owned,"item")!=0
	var style: Dictionary = Characters.ROSTER.get(hero,{}).get("style",{})
	for event in card.hooks:
		for e in card.hooks[event]:
			var guard: Dictionary = e.get("if",{})
			match e.action:
				"guided_draw": weight += 38.0
				"double_draw": weight += 29.0
				"reorder": weight += (1.5 if guard else 6.0)*e.count
				"majority_draw": weight += minf(13,e.draws*2.0)
				"winning_draw": weight += 22.0/maxi(1,e.draw)
				"item":
					weight += _item(e,owned)
					if _uses(owned,"on_item"): synergy += 6
				"choose_wildcard","random_wildcard": weight += 15
				"give_tiles":
					weight += e.tiles.count("wildcard")*19+e.tiles.size()*0.6
					if e.tiles.size()>1 and e.tiles[0]==e.tiles[1]: weight += 5
				"give_pairs": weight += e.count*4.5
				"give_set": weight += 3.5*e.count
				"give_suit": weight += e.count*0.95
				"replace_suit": weight += 10
				"exchange": weight += (e.numbers+e.honors)*3.0
				"reforge": weight += e.get("count",7)*1.6
				"final_exchange": weight += e.count*minf(1.0,5.0/e.draw)
				"carry": weight += 12.0*(remaining-1)/remaining
				"bench": weight += 8.0
				"risk": weight += {"warn":1.0,"probe":4.0,"reveal":7.0}.get(e.mode,0.0)*style.get("defense",1.0)
				"reveal": weight += 3.0
				"technique": weight += 6.0
				"prepare": weight += 6.0 if e.has("cost") else 10.0
				"self_draw_only","deny_win": weight -= 3.0 if guard else 10.0
				"chow_from":
					weight += 8 if e.from=="any" else 4
					if _uses(owned,"on_chow"): synergy += 7
				"choose_tail": weight += 3
				"reduce_wait":
					if own_item: synergy += 5
				"redraft": weight += 4.0/remaining
				"extra_reroll": weight += 3.0 if remaining>=4 else 0.0
				"collect_lines": weight += minf(e.max*0.6,9.0)
				"multiply_fan": weight += (e.value-1)*(2 if guard.has("wall_lt") else 10)
				"suit_fan": weight += e.value*6
				"counter_fan": weight += e.value*0.65
				"add_fan","add_bonus":
					var gain := 5.0 if e.value is String else float(e.value)
					if guard.has("fan_any") or guard.has("fan_all"): gain *= 0.32
					elif not guard.is_empty(): gain *= 0.62
					if guard.get("listening",false) and Cards.find(owned,"winning_draw"): synergy += 5
					if event=="on_discard":
						gain *= mini(6,e.get("limit",6))
						if Cards.find(owned,"double_draw"): synergy += 7
					if event=="on_chow" and Cards.find(owned,"chow_from"): synergy += 6
					if event=="on_item" and own_item: synergy += 5
					if e.get("scope")=="match": gain *= 1.0+(remaining-1)*0.4
					weight += minf(32,gain)*style.get("value",1.0)
	return weight+synergy

static func pick(g, seat: int, offers: Array, rerolls: Array, total: int) -> Dictionary:
	var best := -INF
	var selected := 0
	var ratings := []
	for slot in offers.size():
		var score := _rating(offers[slot],g.cards_for(seat),g.characters[seat],maxi(1,total-g.number))
		ratings.append(score)
		if score>best:
			selected = slot
			best = score
	# Keep the best visible offer as insurance. A refresh only touches one slot.
	var worst := -1
	for slot in offers.size():
		if slot!=selected and rerolls[slot] and (worst<0 or ratings[slot]<ratings[worst]):
			worst = slot
	if worst>=0: return {"op":"reroll","value":worst}
	return {"op":"pick","value":offers[selected]}

static func trade(g, seat: int, data: Dictionary, total: int) -> Dictionary:
	var remaining := maxi(1,total-g.number)
	var hero: int = g.characters[seat]
	var keep: Array = g.cards_for(seat).duplicate()
	var selected := -1
	if not data.target:
		var low := 15.0 if remaining>1 else INF
		for id in data.choices:
			var other := keep.duplicate()
			other.erase(id)
			var score := _rating(id,other,hero,remaining)
			if score<low:
				low = score
				selected = id
		return {"op":"redraft","value":selected}
	keep.erase(data.target)
	var best := _rating(data.target,keep,hero,remaining)
	for id in data.choices:
		var score := _rating(id,keep,hero,remaining)
		if score>best:
			best = score
			selected = id
	return {"op":"replace","value":selected}

static func carry(pool: Array) -> Array:
	if pool.size()<5: return []
	var counts := Tiles.counts(pool)
	var ratings := []
	for t in 34:
		if not counts[t]: continue
		var worth := mini(3,counts[t])*3
		if t<27:
			for d in [-2,-1,1,2]:
				if t+d>=0 and (t+d)/9==t/9 and counts[t+d]>0:
					worth += 3-absi(d)
		for i in counts[t]:
			ratings.append([worth-int(i==3)*4,t])
	ratings.sort()
	ratings.reverse()
	return ratings.slice(0,5).map(func(pair): return pair[1])
