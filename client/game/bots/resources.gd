extends RefCounted

# Evaluate only choices already available to this seat. In particular an
# exchange sees its own pool, and a reorder sees the permitted preview.
const Cards = preload("res://game/augments.gd")
const Tiles = preload("res://game/tiles.gd")
const Scoring = preload("res://game/scoring.gd")
const Edits = preload("res://game/augments/edits.gd")
const Item = preload("res://game/augments/item.gd")
const Basic = preload("res://game/augments/decision_bot.gd")

static func _loose(tiles: Array, wild: int) -> Array:
	var counts := Tiles.counts(tiles)
	var drops := []
	for face in 34:
		if counts[face]!=1 or face==wild: continue
		var links := 0
		if face<27:
			for d in [-2,-1,1,2]:
				if face+d>=0 and (face+d)/9==face/9 and counts[face+d] and face+d!=wild:
					links += 3-absi(d)
		if links<=1: drops.append([links,0 if face>=27 else 1,face])
	drops.sort()
	return drops.map(func(row): return row[2])

static func reforge(g, seat: int) -> Dictionary:
	var faces := _loose(g.hands[seat],g.scoring_wildcard(seat))
	return {"op":"reforge","tiles":faces.slice(0,g.reforge_limit())}

static func bench(p, action: Dictionary) -> Dictionary:
	if not p.game.has_ability(p.seat,"bench") or action.op not in ["discard","discard_pair"]:
		return action
	var slots: Array = p.game.powers[p.seat].bench
	var kept: Array = p.hand.duplicate()
	for face in (action.tiles if action.op=="discard_pair" else [action.value]):
		kept.erase(face)
	var wanted := []
	if p.game.wall.size()>3 and p._best(p.hand).cost>2:
		wanted = _loose(kept,p.joker).slice(0,slots.size())
	# Clear stale slots before filling new ones. Every command reduces the
	# difference, even when the refreshed tile now belongs to a complete set.
	for i in slots.size():
		if slots[i]<0: continue
		if not wanted.has(slots[i]): return {"op":"bench","value":i,"extra":-1}
		wanted.erase(slots[i])
	if not wanted.is_empty() and slots.has(-1):
		return {"op":"bench","value":slots.find(-1),"extra":wanted[0]}
	return action

static func _waits(p) -> Dictionary:
	var rows: Dictionary = p._routes(p.hand,p.board_melds,p.fixed,p.unseen)
	return {"mask":rows[-1][1],"cost":rows[-1][0]} if rows.has(-1) else {"mask":0,"cost":99}

static func _draw_value(p, face: int, counts: Array, waits: Dictionary) -> float:
	if face>=34: return 2.0
	if p.game.Draw.replacement_card(p.game,p.seat,face): return 0.0
	if Scoring.completes(p.hand,p.board_melds,p.joker,face,true):
		var fan: int = p._draw_fan(p.hand,face) if p.hand.count(p.joker)<2 else 1
		return 1000.0+fan
	var gain := 15.0 if waits.mask & (1<<face) else 0.0
	return gain+Basic._value(face,counts,p.joker)+p.suited[face/9]

static func draw(p, preview: Array, supplement := false) -> Dictionary:
	var counts := Tiles.counts(p.hand)
	var waits := _waits(p)
	var values := []
	for t in preview: values.append(_draw_value(p,t,counts,waits))
	var order := range(preview.size())
	order.sort_custom(func(a,b): return values[a]>values[b])
	if supplement: return {"op":"supplement","value":order[0]}
	# Reserve the best one or two legal pickups. Leave the least flexible
	# faces next, and a useful fifth tile if we get another normal rotation.
	var plan: Dictionary = p.game.Draw.plan(p.game,p.seat,false)
	var take := mini(order.size(),1 if plan.reserve else plan.count)
	var rest := order.slice(take)
	rest.reverse()
	return {"op":"stargaze","tiles":order.slice(0,take)+rest}

static func _shape(tiles: Array, joker: int) -> float:
	var counts := Tiles.counts(tiles)
	var score := 0.0
	if joker>=0:
		score = counts[joker]*32.0
		counts[joker] = 0
	for t in 34:
		var n: int = counts[t]
		if not n: continue
		if n>=2: score += 4 if n==2 else 9
		if n>3: score -= (n-3)*2
		if t<27:
			if t%9<=7: score += 2.0*mini(n,counts[t+1])
			if t%9<=6:
				score += mini(n,counts[t+2])
				score += 2.0*mini(n,mini(counts[t+1],counts[t+2]))
	return score

static func exchange(p) -> Dictionary:
	var g = p.game
	var pool: Array = g.powers[p.seat].exchange_pool
	if g.needs_exchange_draw():
		var counts := Tiles.counts(p.hand)
		var waits := _waits(p)
		var values := pool.map(func(t): return _draw_value(p,t,counts,waits))
		return {"op":"swap","value":values.find(values.max())}
	var best := {"op":"finish_exchange"}
	var final := Cards.has(g.effect_card,"final_exchange")
	if final and not g._score(p.seat,-1,g.ScoreMode.CHECK).is_empty(): return best
	var maximum := _shape(p.hand,p.joker)
	var seen := {}
	for i in pool.size():
		var t: int = pool[i]
		if seen.has(t): continue
		seen[t]=true
		for j in p.hand.size():
			var before: int = p.hand[j]
			if before==t or before==p.joker or (j>0 and before==p.hand[j-1]): continue
			var kept: Array = p.hand.duplicate()
			kept.remove_at(j)
			if final and Scoring.completes(kept,p.board_melds,p.joker,t,true):
				return {"op":"swap","value":i,"extra":j}
			# A strictly increasing absolute quality prevents circular swaps.
			var score := _shape(kept+[t],p.joker)
			if score>maximum:
				best = {"op":"swap","value":i,"extra":j}
				maximum = score
	return best

static func _simple(p, id: int, kind: String) -> Array:
	var hand: Array = p.hand
	var wildcard: int = p.game.wildcard
	var latest := Item.last(p.game.rivers[p.seat])
	var candidates := []
	for i in hand.size():
		var from: int = hand[i]
		if i!=hand.rfind(from) or from==wildcard: continue
		var targets := [-1]
		if kind=="copy": targets = range(hand.size())
		elif kind in ["shift","resuit"]: targets = range(Item.TARGETS[kind].size())
		for target in targets:
			var to: int = wildcard
			if kind=="copy":
				to = hand[target]
				if to==from or to==wildcard or target!=hand.find(to): continue
			elif kind!="wildcard":
				to = Item.transform(kind,from,target,wildcard,latest)
				if to<0: continue
			if hand.count(to)+p.fixed[to]>=4: continue
			var cmd := {"op":"item","card":id,"value":i,"extra":target}
			candidates.append([cmd,[i],[to]])
	return candidates

static func _choices(p, data: Dictionary) -> Array:
	if data.is_empty(): return []
	var candidates := []
	var multi := false
	for m in data.modes.size():
		var mode: Dictionary = data.modes[m]
		if mode.max>1 or mode.kind in ["concealed","added","roll_suit"]:
			multi = true
			continue
		var tried := {}
		for i in data.sources:
			if tried.has(data.hand[i]) or not Edits.valid_source(data,m,i): continue
			tried[data.hand[i]]=true
			var targets := Edits.targets(data,m,[i])
			for k in targets.size():
				var cmd := {"op":"prepare" if data.opening else "item","card":data.card,"value":m,"extra":k,"tiles":[i]}
				candidates.append([cmd,[i],targets[k]])
	if multi:
		var cmd := Basic.edit(p.game,p.seat,data)
		if not cmd.is_empty():
			var mode: String = data.modes[cmd.value].kind
			var after: Array = Edits.targets(data,cmd.value,cmd.tiles)[cmd.extra]
			if mode in ["added","concealed","roll_suit"]:
				if mode!="added" or p.danger[after[0]]<3:
					candidates.append([cmd,[],[]])
			else:
				candidates.append([cmd,cmd.tiles,after])
	return candidates

static func _edits(p, candidates: Array, opening: bool, cost: float) -> Dictionary:
	if candidates.is_empty(): return {}
	var short := []
	var backup := {}
	var win := {}
	var top_fan := -1
	for change in candidates:
		if change[1].is_empty():
			backup = change[0]
			continue
		var after: Array = p.hand.duplicate()
		for i in change[1].size():
			after[change[1][i]] = change[2][i]
		if not opening and p.game.drawn>=0 and p.game.double_draws.is_empty():
			var index: int = p.hand.rfind(p.game.drawn)
			var incoming: int = after[index]
			var kept := after.duplicate()
			kept.remove_at(index)
			if Scoring.completes(kept,p.board_melds,p.joker,incoming,true):
				var fan: int = p._draw_fan(kept,incoming) if after.count(p.joker)<3 else 1
				if fan>top_fan:
					top_fan = fan
					win = change[0]
				continue
		var quality := _shape(after,p.joker)
		short.append({"quality":quality,"hand":after,"cmd":change[0]})
	if not win.is_empty(): return win
	if short.is_empty(): return backup
	short.sort_custom(func(a,b): return a.quality>b.quality)
	var waiting: bool = p.hand.size()==13-p.board_melds.size()*3
	var base: Dictionary = p._top(p._options(p.hand,p.board_melds,p.fixed,-1,true)) if waiting else p._best(p.hand)
	var best: float = base.score+cost
	# Only a bounded shortlist receives a full route calculation. Keep
	# scarce charges if changing the hand would not improve it.
	var limit := 2 if not p.game.double_draws.is_empty() else 5
	for i in mini(limit,short.size()):
		var entry: Dictionary = short[i]
		var route: Dictionary = p._top(p._options(entry.hand,p.board_melds,p.fixed,-1,true)) if waiting else p._best(entry.hand)
		if route.score>best:
			best = route.score
			backup = entry.cmd
	return backup

static func prepare(p, data: Dictionary) -> Dictionary:
	var cmd := _edits(p,_choices(p,data),true,0.0)
	return {"op":"skip_prepare"} if cmd.is_empty() else cmd

static func item(p, card: int) -> Dictionary:
	var kind := Cards.item_kind(card)
	var rule := Cards.trait_for(card,"item")
	if kind=="suit":
		var loose := _loose(p.hand,p.joker)
		var route: Dictionary = p._best(p.hand)
		if loose.is_empty() or route.cost<=1: return {}
		var counts := [0,0,0,0]
		for face in 34:
			if route.mask & (1<<face): counts[face/9] += 1
		return {"op":"item","card":card,"value":p.hand.rfind(loose[0]),"extra":counts.find(counts.max())}
	var options := _choices(p,Edits.context(p.game,p.seat,card)) if kind=="choice" else _simple(p,card,kind)
	var price := 1.0
	if rule.has("limit") or rule.has("cost") or rule.has("mode_cost"): price += 3.0
	if rule.has("warning"): price += 15.0
	return _edits(p,options,false,price)
