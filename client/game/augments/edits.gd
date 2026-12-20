extends RefCounted

# Deterministic choices over one private hand. Clients and bots use targets()
# for previews. The referee rebuilds the context before spending anything.
const Cards = preload("res://game/augments.gd")
const Effects = preload("res://game/augments/effects.gd")
const Item = preload("res://game/augments/item.gd")
const Tiles = preload("res://game/tiles.gd")

static func preparations(g, seat: int, card: int) -> Array:
	var options := []
	var p: Dictionary = g.powers[seat]
	var pending: Dictionary = p.get("followup",{})
	if not pending.is_empty() and pending.card==card:
		return [pending.effect]
	var offered: Array = p.abilities.get(card,{}).get("pung_offers",[])
	for effect in Cards.hooks(card,"on_pung" if g.meld_discard else "after_deal"):
		if effect.action!="prepare": continue
		var e: Dictionary = effect
		if g.meld_discard:
			if effect.index not in offered: continue
			e = effect.duplicate()
			e.erase("if") # Conditions and offer count were checked at the meld.
			e.erase("limit")
		if Effects.affordable(g,seat,card,e):
			options.append(e)
	return options

static func _mode(kind: String, caption := "", maximum := 0) -> Dictionary:
	var def: Array = Item.MODES[kind]
	return {"kind":kind,"name":def[0] if caption.is_empty() else caption,
		"min":def[1],"max":maximum if maximum else def[2]}

# A freshly drawn tile is the rightmost copy in the sorted hand. The
# previously held locked copies are the leftmost copies.
static func draw_indices(hand: Array, drawn: int, pair: Array, supplement: bool) -> Array:
	var result := []
	var available := hand.duplicate()
	if supplement and drawn >= 0:
		var index := available.rfind(drawn)
		if index >= 0:
			available[index] = -1
	for i in range(pair.size()-1,-1,-1):
		var index := available.rfind(pair[i])
		result.push_front(index)
		if index >= 0:
			available[index] = -1
	if pair.is_empty() and drawn>=0:
		result.append(hand.rfind(drawn))
	return result

static func _item_mode(g, seat: int, card: int, kind: String) -> Dictionary:
	var p: Dictionary = g.powers[seat]
	var m := _mode(kind)
	match kind:
		"to_suit":
			m.suit = p.picks.get(card,-1)
			if m.suit>=0: m.name = "换成"+Tiles.SUITS[m.suit]
		"river_next","river_across","river_prev":
			var offset: int = {"river_next":1,"river_across":2,"river_prev":3}[kind]
			m.faces = []
			for face in g.rivers[(seat+offset)%4]:
				if not m.faces.has(face): m.faces.append(face)
		"probed_resuit":
			m.faces = p.inspected.filter(func(f): return Effects.dangerous(g,seat,f))
	return m

static func _replays(g, seat: int, card: int) -> Array:
	var p: Dictionary = g.powers[seat]
	var modes := []
	for id in g.cards_for(seat):
		if id==card or not Cards.ITEMS.has(id): continue
		var item := Cards.trait_for(id,"item")
		if item.get("replay",false) or not Effects.matches(g,seat,item.get("if",{}),{},id): continue
		if item.get("drawn_only",false) and not p.active_pickup: continue
		for previous in p.abilities.get(id,{}).get("modes_used",[]):
			if previous in ["added","concealed","wildcard"]: continue
			if not Effects.matches(g,seat,item.get("mode_if",{}).get(previous,{}),{},id): continue
			var kind: String = "roll_suit" if previous=="suit" else previous
			if not Item.MODES.has(kind): continue
			var m := _item_mode(g,seat,id,kind)
			m.origin = id
			m.name = "复·"+m.name
			if item.get("unique_target",false):
				m.used = Effects.used_targets(p,id,item)
			if item.get("drawn_only",false):
				m.fresh = draw_indices(g.hands[seat],g.drawn,g.double_draws,g.supplement_for_pair)
			modes.append(m)
	return modes

static func context(g, seat: int, card: int, opening := false) -> Dictionary:
	if not g.has_card(seat,card):
		return {}
	var hand: Array = g.hands[seat]
	var p: Dictionary = g.powers[seat]
	var modes := []
	var used := []
	var only_new := false
	if opening:
		if g.phase != g.Phase.PREPARE or g.effect_seat != seat or g.effect_card != card:
			return {}
		for e in preparations(g,seat,card):
			modes.append(_mode(e.kind,e.name,e.get("count",0)))
	else:
		var item := Cards.trait_for(card,"item")
		if g.phase != g.Phase.DISCARD or g.turn != seat or g.listening(seat) or item.get("kind")!="choice" or g.item_wait(seat,card)!=0:
			return {}
		only_new = item.get("drawn_only",false)
		if item.get("unique_target",false):
			used = Effects.used_targets(p,card,item)
		for kind in Effects.available_modes(g,seat,card,item):
			modes.append(_item_mode(g,seat,card,kind))
		if item.get("replay",false):
			modes.append_array(_replays(g,seat,card))
	if modes.is_empty():
		return {}
	var fresh := draw_indices(hand,g.drawn,g.double_draws,g.supplement_for_pair) if not opening else []
	var sources := []
	var locks: Array = p.locked_tiles.duplicate()
	locks.append_array(p.get("followup",{}).get("used",[]))
	for i in hand.size():
		if locks.has(hand[i]):
			locks.erase(hand[i])
		elif hand[i]!=g.wildcard and (not only_new or i in fresh):
			sources.append(i)
	var counts := Tiles.counts(hand)
	var added := []
	var concealed := []
	var can_kong: bool = not opening and g.drawn >= 0 and not g.wall.is_empty() and not p.dance_finished
	for group in g.melds[seat]:
		for face in group.tiles:
			counts[face] += 1
		if can_kong and group.kind=="pung" and not g.claims_blocked(seat):
			added.append(group.tiles[0])
	if can_kong:
		for face in 34:
			if hand.count(face)==3:
				concealed.append(face)
	var ends := []
	var river := []
	for row in g.rivers:
		if not row.is_empty() and not ends.has(row.back()):
			ends.append(row.back())
		for face in row:
			if not river.has(face):
				river.append(face)
	river.sort()
	return {"card":card,"opening":opening,"pung":g.meld_discard and opening,"remaining":p.get("followup",{}).get("left",0),"modes":modes,"hand":hand.duplicate(),"sources":sources,
		"wildcard":g.wildcard,"counts":counts,"used":used,"added":added,"concealed":concealed,
		"last":Item.last(g.rivers[seat]),"river_ends":ends,"river":river}

# Godot's JSON decoder returns floats even for an integer-valued index.
static func normalize(raw: Dictionary) -> Dictionary:
	var data := raw.duplicate(true)
	for key in ["hand","sources","counts","used","added","concealed","river_ends","river"]:
		data[key] = Array(PackedInt32Array(data[key]))
	for key in ["wildcard","card","last"]:
		data[key] = int(data[key])
	for m in data.modes:
		m.min = int(m.min)
		m.max = int(m.max)
		if m.has("suit"): m.suit = int(m.suit)
		for key in ["used","fresh","faces"]:
			if m.has(key): m[key] = Array(PackedInt32Array(m[key]))
	return data

static func valid_source(data: Dictionary, mode: int, i: int) -> bool:
	if not data.sources.has(i):
		return false
	var face: int = data.hand[i]
	var m: Dictionary = data.modes[mode]
	if m.has("fresh") and not m.fresh.has(i): return false
	match m.kind:
		"probed_resuit": return face<27 and face in m.faces
		"make_pair": return data.hand.count(face)==1
		"orphan": return Effects._tile_kind(face,"orphan") and data.hand.count(face)>=2
		"wind_dragon": return Effects._tile_kind(face,"wind")
		"shift","swap","balance","resuit","to_suit": return face<27
	return true

# Single-tile choices can be checked in full before prompting the player.
# A multi-tile result depends on the combination and order selected.
static func eligible(data: Dictionary, mode: int) -> Array:
	var m: Dictionary = data.modes[mode]
	var sources: Array = data.sources.filter(func(i): return valid_source(data,mode,i))
	if sources.size()<m.min:
		return []
	if m.max==1:
		return sources.filter(func(i): return not targets(data,mode,[i]).is_empty())
	if m.kind=="swap":
		return sources.filter(func(i): return sources.any(func(j):
			return data.hand[i]/9!=data.hand[j]/9 and not targets(data,mode,[i,j]).is_empty()))
	return sources

static func _random_faces(data: Dictionary, before: int, suit: int) -> Array:
	var choices := []
	for face in range(9*suit,mini(34,9*suit+9)):
		if face!=data.wildcard and face!=before and data.counts[face]<4:
			choices.append(face)
	return choices

static func targets(data: Dictionary, mode: int, indices: Array) -> Array:
	if mode<0 or mode>=data.modes.size():
		return []
	var op: Dictionary = data.modes[mode]
	if indices.size()<op.min or indices.size()>op.max:
		return []
	var before := []
	for i in indices:
		if not i is int or indices.count(i)>1 or not valid_source(data,mode,i):
			return []
		before.append(data.hand[i])
	var candidates := []
	var first: int = before[0]
	match op.kind:
		"shift","echo":
			for target in ([-1] if op.kind=="echo" else [0,1]):
				var face := Item.transform(op.kind,first,target,data.wildcard,data.last)
				if face>=0:
					candidates.append([face])
		"roll_suit":
			for suit in 4:
				var possible := _random_faces(data,first,suit)
				if not possible.is_empty(): candidates.append([possible[0]])
		"resuit","probed_resuit":
			for suit in 3:
				var changed := []
				for tile in before:
					changed.append(Item.transform("resuit",tile,suit,data.wildcard))
				if not changed.has(-1):
					candidates.append(changed)
		"swap":
			if first/9!=before[1]/9:
				candidates.append([first/9*9+before[1]%9,before[1]/9*9+first%9])
		"balance":
			# Use zero-based ranks. The last rank is fixed by the sum.
			var total := 0
			for tile in before:
				total += tile%9
			for a in 9:
				var rest := total-a
				if before.size()==2:
					if rest>=0 and rest<9:
						candidates.append([first/9*9+a,before[1]/9*9+rest])
				else:
					for b in range(maxi(0,rest-8),mini(9,rest+1)):
						candidates.append([first/9*9+a,before[1]/9*9+b,before[2]/9*9+rest-b])
		"to_suit":
			var changed := Item.transform("resuit",first,op.suit,data.wildcard)
			if changed>=0: candidates.append([changed])
		"river_next","river_across","river_prev":
			for face in op.faces:
				candidates.append([face])
		"make_pair","make_pung","copy","orphan","wind","wind_dragon":
			for face in 34:
				var copies: int = data.hand.count(face)
				match op.kind:
					"make_pair": if copies!=1: continue
					"make_pung": if copies!=2: continue
					"copy": if copies==0: continue
					"orphan": if copies>0 or not Effects._tile_kind(face,"orphan"): continue
					"wind": if not Effects._tile_kind(face,"wind"): continue
					"wind_dragon": if not Effects._tile_kind(face,"dragon"): continue
				candidates.append([face])
		"river","river_ends","added","concealed":
			for face in data[op.kind]:
				candidates.append([face])
		"within","choose":
			for face in 34:
				if op.kind=="choose" or face/9==first/9:
					candidates.append([face])
		"sequence":
			for start in 27:
				if start%9<=6:
					candidates.append([start,start+1,start+2])
		"wildcard":
			if data.wildcard>=0:
				candidates.append([data.wildcard])
	var result := []
	for faces in candidates:
		if faces==before or (op.kind!="wildcard" and faces.has(data.wildcard)) or data.used.has(faces[0]) or op.get("used",[]).has(faces[0]):
			continue
		var fits := true
		for face in faces:
			if data.counts[face]-before.count(face)+faces.count(face)>4:
				fits = false
				break
		if fits:
			result.append(faces)
	return result

static func apply(g, seat: int, card: int, opening: bool, mode: int, indices: Array, option: int) -> bool:
	var data := context(g,seat,card,opening)
	if data.is_empty():
		return false
	var choices := targets(data,mode,indices)
	if option<0 or option>=choices.size():
		return false
	var kind: String = data.modes[mode].kind
	var after: Array = choices[option]
	var before := indices.map(func(i): return data.hand[i])
	if kind=="roll_suit":
		var faces := _random_faces(data,before[0],int(after[0])/9)
		after = [faces[g.rng.randi_range(0,faces.size()-1)]]
	var p: Dictionary = g.powers[seat]
	var e: Dictionary = preparations(g,seat,card)[mode] if opening else Cards.trait_for(card,"item")
	if e.has("mode_cost"):
		e = e.duplicate()
		e.cost = e.mode_cost.get(kind,{})
	Effects.consume(p,card,e)
	if e.get("unique_target",false):
		Effects.mark_target(p,card,e,after[0])
	if data.modes[mode].has("used"):
		var origin: int = data.modes[mode].origin
		Effects.mark_target(p,origin,Cards.trait_for(origin,"item"),after[0])
	replace_tiles(g,seat,indices,after)
	if not opening:
		g._set_item_wait(seat,card,e.cooldown)
		Effects.item_used(g,seat,card,kind,after[0])
	g.augment_triggered.emit(seat,card,Cards.CARDS[card].title+" · "+e.name,before,after)
	if opening:
		if e.get("repeat",1)>1:
			var pending: Dictionary = p.get("followup",{"used":[]})
			var next := e.duplicate()
			next.erase("cost")
			next.repeat -= 1
			pending.used.append_array(after)
			p.followup = {"used":pending.used,"effect":next,"left":next.repeat,"card":card}
			if not eligible(context(g,seat,card,true),0).is_empty():
				return true
		p.erase("followup")
		g._next_opening_effect()
	elif kind in ["added","concealed"]:
		return g.declare_kong({"kind":kind,"tile":after[0]})
	return true

# Commit simultaneously. Updating the first face before looking up the next
# would misidentify an equal copy during a swap, including bench and double draws.
static func replace_tiles(g, seat: int, indices: Array, after: Array) -> void:
	var hand: Array = g.hands[seat]
	var bench: Array = g.powers[seat].bench
	var pickup := draw_indices(hand,g.drawn,g.double_draws,g.supplement_for_pair)
	var drawn := hand.rfind(g.drawn) if seat==g.turn and g.phase==g.Phase.DISCARD else -1
	var available := hand.duplicate()
	for slot in bench.size():
		if bench[slot] < 0:
			continue
		var i := available.find(bench[slot])
		if i>=0:
			available[i] = -1
			if indices.has(i):
				bench[slot] = after[indices.find(i)]
	for k in indices.size():
		var idx: int = indices[k]
		hand[idx] = after[k]
		if idx==drawn:
			g.drawn = after[k]
		if not g.double_draws.is_empty() and idx in pickup:
			g.double_draws[pickup.find(idx)] = after[k]
	hand.sort()
	g.Technique.refresh(g,seat)
