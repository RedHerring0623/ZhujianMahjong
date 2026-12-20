extends RefCounted

# One optional before-discard action per hand. Both a pack and a character
# supply the same compiled rule. Private choices never enter public snapshots.
const Tiles = preload("res://game/tiles.gd")
const Scoring = preload("res://game/scoring.gd")

static func river_targets(rivers: Array, seat: int, last: int, wildcard: int) -> Array:
	var result := []
	if last<0 or last>=27 or last==wildcard:
		return result
	for other in 4:
		if other==seat: continue
		for face: int in rivers[other]:
			if face>=27 or face==last or face==wildcard or face%9!=last%9: continue
			var target := (3-last/9-face/9)*9+last%9
			if target!=wildcard and target not in result:
				result.append(target)
	result.sort()
	return result

static func _changes(g, seat: int, targets: Array) -> Array:
	var choices := []
	var hand: Array = g.hands[seat]
	var locks: Array = g.powers[seat].locked_tiles.duplicate()
	var counts := Tiles.counts(hand)
	for meld in g.melds[seat]:
		for face in meld.tiles: counts[face]+=1
	for i in hand.size():
		var before: int = hand[i]
		if locks.has(before):
			locks.erase(before)
			continue
		if before>=27 or before==g.wildcard: continue
		for after: int in targets:
			if before!=after and before/9==after/9 and counts[after]<4:
				choices.append([i,after])
	return choices

# The same physical copy cannot be both discarded and put on display.
# As in Round._discard_pair, unlocked copies leave the hand first.
static func _retained(g, seat: int, discards: Array, chow: bool) -> Array:
	var available: Array = g.hands[seat].duplicate()
	for lock in g.powers[seat].locked_tiles: available.erase(lock)
	for face in discards: available.erase(face)
	var distinct := []
	for face in available:
		if face!=g.wildcard and face not in distinct:
			distinct.append(face)
	distinct.sort()
	var choices := []
	for a: int in distinct:
		if not chow:
			choices.append([a,-1])
		elif a<27:
			for b: int in distinct:
				if b>a and b<=a+2 and b/9==a/9:
					choices.append([a,b])
	return choices

static func _predictions(g, seat: int, discards: Array) -> Array:
	var hand: Array = g.hands[seat].duplicate()
	for face in discards: hand.erase(face)
	var wins := Scoring.wait_patterns(hand,g.melds[seat],g.scoring_wildcard(seat),posmod(seat-g.dealer,4),g.round_wind())
	var choices := []
	for truth: int in wins:
		if truth==g.wildcard: continue
		var first := truth/9*9
		for decoy in range(first,mini(34,first+9)):
			if decoy!=g.wildcard and not wins.has(decoy):
				choices.append([truth,decoy])
	return choices

static func _discards(g, seat: int) -> Array:
	var playable: Array = g.Decisions.playable(g,seat)
	var rows := []
	playable.sort()
	for i in playable.size():
		if i and playable[i]==playable[i-1]: continue
		if g.double_draws.is_empty():
			rows.append([playable[i]])
		else:
			for j in range(i+1,playable.size()):
				if j>i+1 and playable[j]==playable[j-1]: continue
				rows.append([playable[i],playable[j]])
	return rows

# Group choices by legal discard, with an empty discard for a free hand edit.
# Rebuilding this projection at commit time also rejects stale indices and
# guessed private selections. No queries advance the RNG or spend the skill.
static func context(g, seat: int) -> Dictionary:
	if g.phase!=g.Phase.DISCARD or g.turn!=seat or g.listening(seat) or g.powers[seat].has("technique"):
		return {}
	var e: Dictionary = g.technique_for(seat)
	if e.is_empty(): return {}
	var data := {"kind":e.kind,"name":e.name,"hand":g.hands[seat].duplicate(),"wildcard":g.wildcard,"groups":[],"reason":""}
	data.locks = g.powers[seat].locked_tiles.duplicate()
	data.meld_discard = g.meld_discard
	data.bench = g.powers[seat].bench.duplicate()
	data.pickups = g.Edits.draw_indices(data.hand,g.drawn,g.double_draws,g.supplement_for_pair)
	match e.kind:
		"river_complement":
			var row: Array = g.rivers[seat]
			data.targets = river_targets(g.rivers,seat,-1 if row.is_empty() else int(row.back()),g.wildcard)
			var changes := _changes(g,seat,data.targets)
			if not changes.is_empty():
				data.groups.append({"tiles":[],"choices":changes})
			else:
				data.reason = "自己的河尾和对手弃牌需同点异门" if data.targets.is_empty() else "没有可改的同门手牌"
		"show_chow","guard_face":
			var chow: bool = e.kind=="show_chow"
			if g.wall.is_empty() or g.powers[seat].dance_finished:
				data.reason = "已不能主动摸牌"
			elif chow and g.claims_blocked(seat):
				data.reason = "当前无法吃牌"
			else:
				for discards in _discards(g,seat):
					var choices := _retained(g,seat,discards,chow)
					if not choices.is_empty():
						data.groups.append({"tiles":discards,"choices":choices})
				if data.groups.is_empty():
					data.reason = "出牌后需保留一搭数牌" if chow else "出牌后需保留未锁定的非癞子牌"
		"predict_suit":
			var opponents := []
			for other in 4:
				if other!=seat: opponents.append([other,-1])
			for discards in _discards(g,seat):
				# Unlike a revealed pair, the player's order is significant.
				var orders := [discards]
				if discards.size()==2 and discards[0]!=discards[1]:
					orders.append([discards[1],discards[0]])
				for order in orders:
					if order[0]<27 and order[0]!=g.wildcard:
						data.groups.append({"tiles":order,"choices":opponents})
			if data.groups.is_empty():
				data.reason = "首张须为可打出的非癞子数牌"
		"predict_wait":
			for discards in g.listen_discards(seat):
				var choices := _predictions(g,seat,discards)
				if not choices.is_empty():
					data.groups.append({"tiles":discards,"choices":choices})
			if data.groups.is_empty():
				data.reason = "需能报听，并有同类的真、假听张"
	return data

static func act(g, seat: int, value: int, extra: int, tiles: Array) -> bool:
	var data := context(g,seat)
	if data.is_empty(): return false
	var discards := tiles.duplicate()
	if data.kind!="predict_suit": discards.sort()
	var choice := [value,extra]
	if not data.groups.any(func(row): return row.tiles==discards and row.choices.has(choice)):
		return false
	var e: Dictionary = g.technique_for(seat)
	var p: Dictionary = g.powers[seat]
	var state := {"kind":e.kind,"faces":[]}
	if e.kind=="river_complement":
		var before: int = g.hands[seat][value]
		p.technique = state
		g.Edits.replace_tiles(g,seat,[value],[extra])
		g.technique_used.emit(seat,e.name,[before],[extra])
		return true
	if e.kind=="predict_suit":
		state.target = value
		state.suit = int(discards[0])/9
	else:
		state.faces = [value] if extra<0 else [value,extra]
		state.faces.sort()
		if e.kind=="predict_wait":
			state.truth = value
		else:
			state.at = p.active_draws+e.draws
	# Publish the marker in the same frame as the discard. An invalid
	# submission leaves neither a pending marker nor a spent activation.
	p.technique = state
	var ok: bool
	if e.kind=="predict_wait":
		ok = g.declare_listen(seat,discards)
	elif tiles.size()==2:
		ok = g.discard_pair(tiles)
	else:
		ok = g.discard(tiles[0])
	if not ok:
		p.erase("technique")
		return false
	g.technique_used.emit(seat,e.name,[],[])
	return true

# Called only on actual transitions. A lost mark never comes back when a
# matching tile is subsequently drawn or the player re-declares listening.
static func refresh(g, seat: int) -> void:
	var p: Dictionary = g.powers[seat]
	if not p.has("technique"): return
	var state: Dictionary = p.technique
	if state.faces.is_empty(): return
	match state.kind:
		"show_chow":
			if p.active_draws>=state.at or p.dance_finished or g.listening(seat) or not g._contains_tiles(g.hands[seat],state.faces):
				state.faces = []
		"guard_face":
			if not g.hands[seat].has(state.faces[0]) or (p.dance_finished and p.active_draws<state.at):
				state.faces = []
		"predict_wait":
			if not p.get("listening",false):
				state.faces = []
				state.erase("truth")

static func matches_chow(g, seat: int, face: int, first: int) -> bool:
	var p: Dictionary = g.powers[seat]
	var state: Dictionary = p.get("technique",{})
	if state.get("kind")!="show_chow" or state.faces.is_empty() or p.active_draws>=state.at or g.listening(seat):
		return false
	var pair := [first,first+1,first+2]
	pair.erase(face)
	return pair==state.faces

static func complete_chow(g, seat: int, face: int, first: int) -> bool:
	if not matches_chow(g,seat,face,first): return false
	var state: Dictionary = g.powers[seat].technique
	state.faces = []
	state.earned = true
	return true

static func protected_face(g, seat: int) -> int:
	var p: Dictionary = g.powers[seat]
	var state: Dictionary = p.get("technique",{})
	if state.get("kind")=="guard_face" and not state.faces.is_empty() and p.active_draws>=state.at:
		return state.faces[0]
	return -1

static func discard(g, tiles: Array) -> int:
	var p: Dictionary = g.powers[g.turn]
	var face := protected_face(g,g.turn)
	p.erase("protected_discard")
	if tiles.has(face):
		p.technique.faces = []
		# The other physical copy can still be won when both faces match.
		if tiles.count(face)==1:
			p.protected_discard = face
		return face
	refresh(g,g.turn)
	return -1

# Settle each observer once, before claims are scored. Never inspect a
# target's hand or infer a discard from the river (it may be claimed).
static func resolve_discard(g, seat: int, first: int) -> void:
	for owner in 4:
		var state: Dictionary = g.powers[owner].get("technique",{})
		if state.get("kind")!="predict_suit" or state.get("target",-1)!=seat:
			continue
		var rule: Dictionary = g.technique_for(owner)
		var hit: bool = first/9==state.suit
		state.erase("target")
		state.erase("suit")
		var caption: String = rule.name+" · 落空"
		if hit:
			state.earned = true
			caption = "%s · +%d 番"%[rule.get("bonus_name",rule.name),rule.value]
		g.technique_resolved.emit(owner,caption,[first])

static func bonus(g, seat: int, win: int) -> int:
	var p: Dictionary = g.powers[seat]
	var state: Dictionary = p.get("technique",{})
	if state.get("earned",false) or (state.get("truth",-1)==win and p.get("listening",false)):
		return g.technique_for(seat).get("value",0)
	return 0

static func status(g, owner: int, viewer: int) -> Dictionary:
	var e: Dictionary = g.technique_for(owner)
	if e.is_empty(): return {}
	var p: Dictionary = g.powers[owner]
	var state: Dictionary = p.get("technique",{})
	var data := {"kind":e.kind,"name":e.name,"used":not state.is_empty(),"faces":state.get("faces",[]).duplicate()}
	if e.has("draws"): data.interval = e.draws
	if e.has("value"): data.reward = e.value
	if state.has("target"):
		data.target = state.target
		data.suit = state.suit
	if state.has("at") and not data.faces.is_empty():
		data.draws = maxi(0,state.at-p.active_draws)
	if state.get("earned",false):
		data.earned = e.value
	if viewer==owner and state.has("truth"):
		data.truth = state.truth
	return data
