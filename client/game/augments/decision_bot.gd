extends RefCounted

# These plans see the same projections as the player. In particular a risk
# probe can only influence choices after the referee has counted the query.
const Cards = preload("res://game/augments.gd")
const Decisions = preload("res://game/augments/decisions.gd")
const Edits = preload("res://game/augments/edits.gd")
const Scoring = preload("res://game/scoring.gd")
const Tiles = preload("res://game/tiles.gd")
const TechniqueBot = preload("res://game/augments/technique_bot.gd")

static func mandatory(g, seat: int) -> Dictionary:
	if g.actor()!=seat:
		return {}
	var data := Decisions.view(g,seat)
	if data.has("suits"):
		if data.suits[0]>=34:
			return {"op":"choose_suit","value":data.suits[posmod(g.number+seat,4)]}
		var best: int = data.suits[0]
		var best_score := -1
		for suit in data.suits:
			var priority := 0
			for card in g.cards_for(seat):
				if Cards.SUITS.get(card,-1)==suit:
					priority += 5
			for tile in g.pending_carry[seat]:
				priority += int(tile/9==suit)
			if priority>best_score:
				best_score = priority
				best = suit
		return {"op":"choose_suit","value":best}
	if data.has("pledge"):
		var id: int = data.effect_card
		var accept: bool = not Cards.has(id,"seal_wildcard") or not g.hands[seat].has(g.wildcard)
		return {"op":"pledge","card":id,"value":int(accept)}
	if data.has("prepare"):
		var cmd := edit(g,seat,data.prepare)
		return {"op":"skip_prepare"} if cmd.is_empty() else cmd
	if data.has("tail"):
		var best := 0
		var rating := -INF
		for i in data.tail.size():
			var face: int = data.tail[i]
			var score := 2.0
			if face<34:
				if Scoring.completes(g.hands[seat],g.melds[seat],g.scoring_wildcard(seat),face,true):
					return {"op":"supplement","value":i}
				score = _value(face,Tiles.counts(g.hands[seat]),g.scoring_wildcard(seat))
			if score>rating:
				best = i
				rating = score
		return {"op":"supplement","value":best}
	return {}

static func _value(face: int, counts: Array, wild: int) -> float:
	if face==wild:
		return 20.0
	var score := 3.0*mini(2,counts[face])
	if face<27:
		for delta in [-2,-1,1,2]:
			var other: int = face+delta
			if other>=0 and other/9==face/9 and counts[other]>0:
				score += 1.3 if absi(delta)==1 else 0.6
	return score

static func _can_win(g, seat: int, hand: Array) -> bool:
	if g.drawn<0 or g.powers[seat].dance_finished:
		return false
	if not g.double_draws.is_empty():
		return false # The standard double-draw scorer will try both next.
	var face: int = hand.back()
	return Scoring.completes(hand.slice(0,-1),g.melds[seat],g.scoring_wildcard(seat),face,true)

static func edit(g, seat: int, data: Dictionary) -> Dictionary:
	if data.is_empty() or data.sources.is_empty():
		return {}
	var hand: Array = data.hand
	var counts := Tiles.counts(hand)
	var order: Array = data.sources.duplicate()
	order.sort_custom(func(a,b): return _value(hand[a],counts,g.scoring_wildcard(seat))<_value(hand[b],counts,g.scoring_wildcard(seat)))
	var best := {}
	var rating := 0.0
	for mode in data.modes.size():
		var m: Dictionary = data.modes[mode]
		var eligible := order.filter(func(i): return Edits.valid_source(data,mode,i))
		# Try changing isolated tiles before breaking up complete groups.
		for n in range(m.min,mini(eligible.size(),m.max)+1):
			for k in range(n-1,mini(eligible.size(),n+3)):
				var indices := eligible.slice(0,n-1)+[eligible[k]]
				var candidates := Edits.targets(data,mode,indices)
				var left := counts.duplicate()
				for idx in indices:
					left[hand[idx]] -= 1
				var baseline := 0.0
				for idx in indices:
					baseline += _value(hand[idx],left,g.scoring_wildcard(seat))
				for option in candidates.size():
					var after: Array = candidates[option]
					var candidate := hand.duplicate()
					var score := -baseline
					for i in indices.size():
						candidate[indices[i]] = after[i]
						score += _value(after[i],left,g.scoring_wildcard(seat))
					if m.kind in ["added","concealed"]:
						score += 9.0
					elif m.kind=="sequence":
						score += 5.0
					elif not data.opening and _can_win(g,seat,candidate):
						score += 500.0
					if score>rating:
						rating = score
						best = {"op":"prepare" if data.opening else "item","value":mode,"extra":option,"tiles":indices}
						if not data.opening:
							best.card = data.card
	return best

static func _wants_listen(g, seat: int) -> bool:
	for card in g.cards_for(seat):
		if Cards.has(card,"winning_draw") or Cards.has(card,"withdraw_listen") or not Cards.hooks(card,"on_listen").is_empty():
			return true
		for e in Cards.hooks(card,"on_win"):
			if e.get("if",{}).get("listening",false):
				return true
	return false

static func discard(g, seat: int, first: int, planner = null) -> Dictionary:
	var tiles := [first]
	if planner==null and not g.double_draws.is_empty():
		tiles.append(g.bot_discard(first))
	var risk: Dictionary = Decisions.risk(g,seat) if planner==null else planner.risk_view
	var skill := {}
	var prefer_listen := _wants_listen(g,seat)
	if planner!=null or not g.technique_for(seat).is_empty():
		var plan: Dictionary = planner.play(prefer_listen) if planner!=null else TechniqueBot.new(g,seat,risk).choose(tiles,prefer_listen)
		skill = plan.skill
		tiles = plan.tiles.duplicate()
		if tiles.is_empty(): return skill
		prefer_listen = plan.listen
	var listen := false
	if prefer_listen and skill.is_empty():
		var choices: Array = g.listen_discards(seat)
		if not choices.is_empty():
			listen = true
			var sorted := tiles.duplicate()
			sorted.sort()
			tiles = sorted if choices.has(sorted) else choices[0].duplicate()
	if risk.get("warning",false) or risk.get("charges",0)>0:
		var playable := Decisions.playable(g,seat)
		for face in tiles:
			playable.erase(face)
		for i in tiles.size():
			if risk.remaining>0 and not risk.checked.has(tiles[i]):
				return {"op":"probe","value":tiles[i]}
			if risk.get("charges",0)>0 and not risk.inspected.has(tiles[i]) and (not risk.checked.has(tiles[i]) or tiles[i] in risk.danger):
				return {"op":"probe","value":tiles[i],"card":risk.inspect}
			if tiles[i] not in risk.danger:
				continue
			if risk.guard>0 and not tiles.has(g.Technique.protected_face(g,seat)):
				tiles.push_front(tiles.pop_at(i))
				return {"op":"guard","value":int(listen),"tiles":tiles}
			if not listen:
				for face in playable:
					if face not in risk.danger:
						tiles[i] = face
						playable.erase(face)
						break
	if not skill.is_empty() and tiles==skill.tiles:
		return skill
	if listen:
		return {"op":"listen","tiles":tiles}
	if tiles.size()==2:
		return {"op":"discard_pair","tiles":tiles}
	return {"op":"discard","value":tiles[0]}
