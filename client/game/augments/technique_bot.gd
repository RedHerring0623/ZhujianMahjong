extends RefCounted

# A fresh evaluator for one bot decision. The stock is inferred from the
# observer's hand and publicly visible tiles. Never sample the actual wall.
const Tiles = preload("res://game/tiles.gd")
const Scoring = preload("res://game/scoring.gd")
const Technique = preload("res://game/augments/technique.gd")
const Cards = preload("res://game/augments.gd")

var game
var seat: int
var hand: Array
var rule: Dictionary
var plan: Dictionary
var marks: Dictionary
var unseen := PackedInt32Array()
var fixed := PackedInt32Array()
var danger := PackedFloat32Array()
var has_chow := false
var late: bool
var leading: bool
var gap: int
var threats := 0
var has_signals := false
var joker: int
var protected_tile: int
var line_finishes := {}

func _init(g, owner: int, risk: Dictionary) -> void:
	game = g
	seat = owner
	hand = g.hands[seat]
	rule = g.technique_for(seat)
	plan = g._bot_plan(seat)
	marks = Technique.status(g,seat,seat)
	joker = g.scoring_wildcard(seat)
	protected_tile = Technique.protected_face(g,seat)
	if rule.get("kind")=="predict_suit" and not marks.used:
		_find_line_finishes()
	late = g.wall.size()<24
	var rivals: Array = g.scores.duplicate()
	rivals.remove_at(seat)
	gap = rivals.max()-g.scores[seat]
	leading = gap<0
	unseen.resize(34)
	unseen.fill(4)
	fixed.resize(34)
	danger.resize(34)
	for other in 4:
		if g.can_see_hand(seat,other):
			_count(g.hands[other])
		_count(g.rivers[other])
		var suits := [0,0,0,0]
		for meld in g.melds[other]:
			_count(meld.tiles)
			if seat==other:
				has_chow = has_chow or meld.kind=="chow"
				for face in meld.tiles: fixed[face]+=1
			else:
				suits[meld.tiles[0]/9]+=1
		if seat==other: continue
		var shown := Technique.status(g,other,seat)
		if not shown.is_empty() and not shown.faces.is_empty():
			if shown.kind=="predict_wait":
				for face in shown.faces: danger[face]+=3.5
			elif not g.can_see_hand(seat,other):
				_count(shown.faces)
		var ready: bool = g.powers[other].get("listening",false)
		threats += int(ready)
		for face in 34:
			# A repeated discard is evidence only, never immunity.
			var pressure := 1.6 if ready else 0.2
			pressure += 0.65*suits[face/9] if face<27 else 0.0
			if face in g.rivers[other]: pressure *= 0.45
			if face<27 and face%9 in [0,8]: pressure *= 0.72
			danger[face]+=pressure
	for face in 34:
		danger[face] *= 0.5+unseen[face]*0.15
	for face in risk.get("checked",[]):
		danger[face] = 0
	for face in risk.get("danger",[]):
		danger[face] = 120
	if protected_tile>=0: danger[protected_tile] = 0
	has_signals = threats>0 or Array(danger).max()>=1.9 or late

# A small tie-breaker for completing any configured discard line. This
# reads the same per-card record as the rules, including claimed discards.
func _find_line_finishes() -> void:
	for id in game.cards_for(seat):
		var e := Cards.trait_for(id,"collect_lines")
		if e.is_empty() or game.Effects.bonus_for(game.powers[seat],id)>=e.max: continue
		var seen: Array = game.Effects.used_targets(game.powers[seat],id,e)
		for suit in (3 if e.get("same_suit",false) else 1):
			for line in e.lines:
				var missing: Array = line.filter(func(rank): return not seen.has(9*suit+rank-1))
				if missing.size()==1:
					for i in (1 if e.get("same_suit",false) else 3):
						line_finishes[9*(suit+i)+missing[0]-1] = true

func _count(tiles: Array) -> void:
	for face in tiles:
		if face<34:
			unseen[face] = maxi(0,unseen[face]-1)

func _outs(mask: int) -> int:
	var n := 0
	for face in 34:
		if mask & (1<<face): n+=unseen[face]
	return n

# The existing native planner evaluates the number of draws still needed
# and the faces that advance the hand. Bound evaluation to legal discards.
func _route(held: Array, first := -1, chow := -1) -> Dictionary:
	var counts := Tiles.counts(held)
	var groups := fixed
	if chow>=0:
		groups = fixed.duplicate()
		for t in range(chow,chow+3): groups[t]+=1
	var routes := McrCalculator.discard_routes(counts,unseen,groups,joker,game.melds[seat].size()+int(chow>=0),has_chow or chow>=0)
	var best := {"score":-INF,"cost":99,"outs":0,"tiles":[]}
	for tile: int in routes:
		if chow<0 and not game.meld_discard and counts[tile]<=game.powers[seat].locked_tiles.count(tile):
			continue
		var row = routes[tile]
		var outs := _outs(row[1])
		var score: float = -100.0*row[0]+minf(outs,60)
		var penalty := 10.0 if leading or late else 4.0
		score -= danger[tile]*penalty
		if first>=0: score -= danger[first]*penalty
		if tile==joker: score -= 12
		if plan.suit>=0 and game._bot_wants_suit(plan,tile): score -= 7
		if plan.pattern==game.BotPattern.SEVEN_PAIRS and counts[tile]%2==0: score -= 6
		if tile==protected_tile: score += 1.5
		if line_finishes.has(tile): score += 1.0
		if marks.used and marks.kind=="show_chow" and tile in marks.faces and counts[tile]==1: score -= 5
		if not marks.used and rule.kind=="river_complement" and not late:
			for target: int in Technique.river_targets(game.rivers,seat,tile,game.wildcard):
				# A future weave pays off when we can keep a spare tile
				# of this suit, with a gap to fill or a pair to finish.
				if held.any(func(f): return f!=game.wildcard and f!=target and f/9==target/9):
					score+=2.5+2*int(counts[target]==1)
					if target%9 in range(1,8) and counts[target-1] and counts[target+1]: score+=4
		if score>best.score:
			best = {"score":score,"cost":row[0],"outs":outs,"tiles":[tile] if first<0 else [first,tile]}
	return best

func _best(tiles: Array) -> Dictionary:
	if game.double_draws.is_empty(): return _route(tiles)
	var best := {"score":-INF,"cost":99,"outs":0,"tiles":[]}
	var seen := {}
	for face in tiles:
		if seen.has(face) or (not game.meld_discard and tiles.count(face)<=game.powers[seat].locked_tiles.count(face)):
			continue
		seen[face] = true
		var remaining := tiles.duplicate()
		remaining.erase(face)
		var candidate := _route(remaining,face)
		if candidate.score>best.score: best=candidate
	return best

func _skill(pair: Array, discards: Array) -> Dictionary:
	return {"op":"technique","value":pair[0],"extra":pair[1],"tiles":discards}

func _weave(row: Dictionary, best: Dictionary) -> Dictionary:
	var result := {}
	var min_gain := 1.0 if leading or late else 4.0
	var tried := {}
	for choice in row.choices:
		var before: int = hand[choice[0]]
		var after: int = choice[1]
		if tried.has([before,after]): continue
		tried[[before,after]] = true
		var altered := hand.duplicate()
		altered[choice[0]] = after
		if game.drawn>=0 and game.double_draws.is_empty() and Scoring.completes(altered.slice(0,-1),game.melds[seat],joker,altered.back(),true):
			return _skill(choice,[])
		var route := _best(altered)
		var gain: float = route.score-best.score
		if gap>0 and not late:
			var same := 0
			for suit in 3:
				same += int(altered.has(suit*9+after%9))
			gain += 2 if same==3 else 0
		if gain>min_gain and after not in route.tiles:
			min_gain = gain
			result = _skill(choice,[])
	return result

func _lead(row: Dictionary, best: Dictionary) -> Dictionary:
	if best.cost<=1 or plan.pattern in [game.BotPattern.SEVEN_PAIRS,game.BotPattern.ALL_PUNGS]:
		return {}
	if not leading and not late and game.melds[seat].is_empty():
		for id in game.cards_for(seat):
			for e in Cards.hooks(id,"on_win"):
				if e.get("if",{}).get("closed",false) and e.get("value",0)>=rule.value:
					return {}
	var result := {}
	var top := -INF
	for pair in row.choices:
		var a: int = pair[0]
		var b: int = pair[1]
		if plan.suit>=0 and a/9!=plan.suit: continue
		var held := hand.duplicate()
		for tile in row.tiles+pair: held.erase(tile)
		var copies := 0
		var value := -INF
		for first in range(maxi(a/9*9,b-2),mini(a/9*9+6,a)+1):
			var need := 3*first+3-a-b
			if not unseen[need]: continue
			var next := _route(held,-1,first)
			if next.cost>=best.cost: continue
			copies += unseen[need]
			value = maxf(value,next.score)
		if not copies: continue
		var rating := value+copies*(4.0 if leading else 2.0)
		if rating>top:
			top = rating
			result = _skill(pair,row.tiles)
	return result

func _cover(row: Dictionary, best: Dictionary) -> Dictionary:
	if not has_signals and game.powers[seat].active_draws<(3 if leading else 6): return {}
	if best.cost<=1 and not threats: return {}
	var choice := []
	var rating := -INF
	for pair in row.choices:
		var face: int = pair[0]
		var score := danger[face]
		if plan.suit>=0 and not game._bot_wants_suit(plan,face): score+=1
		if hand.count(face)>1: score-=0.35
		if score>rating:
			rating = score
			choice = pair
	return _skill(choice,row.tiles) if not choice.is_empty() else {}

func _predict(data: Dictionary, best: Dictionary) -> Dictionary:
	if leading and best.cost==1 and best.outs>=7: return {}
	var result := {}
	var rating := -INF
	for row in data.groups:
		var penalty := 0.0
		for face in row.tiles: penalty+=danger[face]
		if penalty>100: continue
		var estimates := {}
		for pair in row.choices:
			var truth: int = pair[0]
			var fake: int = pair[1]
			if not unseen[truth]: continue
			if not estimates.has(truth):
				var held := hand.duplicate()
				for face in row.tiles: held.erase(face)
				held.append(truth)
				var score := Scoring.evaluate(held,game.melds[seat],joker,truth,0,posmod(seat-game.dealer,4),game.round_wind(),game.flowers[seat].size())
				estimates[truth] = score.get("fan",0)+rule.value
			var value := unseen[truth]*5.0+unseen[fake]-penalty*3
			if fake in game.rivers[seat]: value-=2
			if game.number==5 and gap>0 and 32+estimates[truth]>gap: value+=12
			if value>rating:
				rating = value
				result = _skill(pair,row.tiles)
	return result

# Keep the chosen route and risk checks. For a double discard, either
# order can be proposed, but only the first face sets the prediction.
func _predict_suit(data: Dictionary, tiles: Array) -> Dictionary:
	var result := {}
	var rating := -INF
	var reversed := tiles.duplicate()
	reversed.reverse()
	for row in data.groups:
		if row.tiles!=tiles and row.tiles!=reversed: continue
		var suit := int(row.tiles[0])/9
		for choice in row.choices:
			var other: int = choice[0]
			var distance := posmod(other-seat,4)
			var value := -0.1*distance
			if game.listening(other):
				# A locked hand discards its draw. Only count unseen faces.
				for face in range(suit*9,suit*9+9): value+=unseen[face]*0.04
			else:
				var river: Array = game.rivers[other]
				for index in mini(5,river.size()):
					if int(river[-1-index])/9==suit: value+=1.0/(index+1)
				for meld in game.melds[other]:
					if meld.kind!="concealed":
						value += -0.6 if int(meld.tiles[0])/9==suit else 0.2
			if value>rating:
				rating = value
				result = _skill(choice,row.tiles)
	return result

func choose(fallback: Array, prefer_listen: bool) -> Dictionary:
	var best := _best(hand)
	var tiles: Array = fallback if best.tiles.is_empty() else best.tiles
	var skill := {}
	var data := Technique.context(game,seat)
	var listen: bool = prefer_listen or (rule.kind=="predict_wait" and not marks.used)
	if not data.get("groups",[]).is_empty():
		match rule.kind:
			"river_complement":
				skill = _weave(data.groups[0],best)
			"predict_wait":
				skill = _predict(data,best)
			"predict_suit":
				if not prefer_listen or game.listen_discards(seat).is_empty():
					skill = _predict_suit(data,tiles)
			"guard_face","show_chow":
				var ordered := tiles.duplicate()
				ordered.sort()
				for row in data.groups:
					if row.tiles==ordered:
						skill = _lead(row,best) if rule.kind=="show_chow" else _cover(row,best)
						break
	if not skill.is_empty(): tiles = skill.tiles
	return {"tiles":tiles,"skill":skill,"listen":listen}
