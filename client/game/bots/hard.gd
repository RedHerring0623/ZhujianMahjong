extends "res://game/augments/technique_bot.gd"

# One decision, never a clone of the live round. The base evaluator collects
# the seat's visible tiles, public signals and legitimately queried risks.
# Each pair in a native row is [draws needed to win, improving face mask].
enum Path { BEST = 0, ORDINARY = 2, PUNGS = 4, PAIRS = 6, PURE = 8, MIXED = 10, SPECIAL = 12 }
const FALLBACK_STYLE := {"value":1.0,"speed":1.0,"defense":1.0,"open":0.0}
var style: Dictionary
var risk_view: Dictionary
var speed: float
var value: float
var caution: float
var closing: bool
var open_cost := 0.0
var suited := [0.0,0.0,0.0,0.0]
var board_melds: Array
var _choice := {}
var _known_losses := {}
var patterns := PackedFloat32Array()

func _init(g, owner: int, risk: Dictionary) -> void:
	super(g,owner,risk)
	risk_view = risk
	board_melds = game.melds[seat]
	style = game.Characters.ROSTER.get(game.characters[seat],{}).get("style",FALLBACK_STYLE)
	closing = _final_hand(game)
	var chase := closing and gap>36
	var protect: bool = (closing and leading) or (game.number>=3 and gap < -55)
	speed = style.speed*(1.16 if protect or late else 1.0)
	value = style.value*(1.55 if chase else (0.7 if protect else 1.0))
	caution = style.defense*(1.6 if protect else (0.70 if chase else 1.0))
	if late: caution *= 1.25
	if game.Effects.closed(game,seat):
		open_cost = 17.0
		for id in game.cards_for(seat):
			for e in Cards.hooks(id,"on_win"):
				if e.get("if",{}).get("closed",false):
					open_cost += minf(25.0,e.value*2.3)
	for id in game.cards_for(seat):
		for e in Cards.hooks(id,"on_win"):
			if e.action=="suit_fan": suited[e.suit] += e.value
			if e.get("if",{}).get("chosen_flush",false):
				var chosen: int = game.powers[seat].picks.get(id,-1)
				if chosen in [0,1,2]: suited[chosen] += e.value*0.3
	_read_table()
	_plan_sequences()

static func _final_hand(g) -> bool:
	# The standard table keeps rotating indefinitely, including hand five.
	return g.multiplayer_names.size()==4 and g.number==5

static func accepts_win(g, owner: int, payer: int, fan: int) -> bool:
	if fan<1: return false
	if g.pass_locked(owner) or g.wall.size()<5: return true
	var draw := payer<0
	var gain := 24+fan*(3 if draw else 1)
	var chase := false
	if _final_hand(g):
		var shortfall := -1000000
		for other in 4:
			if owner==other: continue
			var loss := 8+(fan if draw or payer==other else 0)
			shortfall = maxi(shortfall,g.scores[other]-loss-g.scores[owner]-gain)
		if shortfall<0: return true
		# Take a realistic shot at first. Don't throw away a valuable finish
		# to chase a gap even a substantially better draw cannot close.
		chase = shortfall<=32 and fan<12 and g.wall.size()>=16
	if draw or g.powers[owner].dance_finished or (not chase and (fan>=8 or g.wall.size()<32)):
		return true
	return not g.HardBot.new(g,owner,{})._worth_waiting(gain,chase)

func _worth_waiting(gain: int, chase: bool) -> bool:
	var rows := _routes(hand,board_melds,fixed,unseen)
	if not rows.has(-1) or rows[-1][0]!=1: return false
	var mask: int = rows[-1][1]
	var total := 0
	var outs := 0
	var weighted := 0.0
	var overtakes := 0
	for t in 34:
		total += unseen[t]
		if not unseen[t] or not (mask & (1<<t)): continue
		if hand.count(joker)+int(t==joker)>2: continue
		var fan := _draw_fan(hand,t)
		if fan<=0: continue
		outs += unseen[t]
		weighted += (24+3*fan)*unseen[t]
		if 32+4*fan>gap: overtakes += unseen[t]
	if not outs: return false
	# Conservative horizon to account for opponents winning first. A point
	# win is already worth three base payments. Passing needs a real upside.
	var turns := minf(8.0,game.wall.size()/4.0)/(1.0+0.6*threats)
	if game.has_ability(seat,"double_draw"): turns *= 2.0
	if not game.listening(seat):
		var peek := Cards.trait_for(game.ability(seat,"reorder"),"reorder")
		if not peek.is_empty() and not peek.has("if"): turns *= minf(peek.count,3)
	if chase and overtakes>0 and turns*overtakes/total>=0.09: return true
	var chance := 1.0-pow(1.0-float(outs)/total,turns)
	return chance*(weighted/outs+12.0)>gain+12.0

func _plan_sequences() -> void:
	patterns.resize(34)
	if late or board_melds.size()>3: return
	var counts := Tiles.counts(hand)
	# Three matching chows, mixed straight and pure straight. Already open
	# groups count only when the full chow matches a target.
	for rank in 7:
		_keep_runs(counts,[rank,9+rank,18+rank],8.0)
	for a in 3:
		_keep_runs(counts,[9*a,9*a+3,9*a+6],16.0)
		for b in 3:
			if a!=b: _keep_runs(counts,[9*a,9*b+3,9*(3-a-b)+6],8.0)

func _keep_runs(counts: Array, starts: Array, fan: float) -> void:
	var spare := 1
	for m in board_melds:
		if m.kind=="chow" and starts.has(m.tiles[0]):
			starts.erase(m.tiles[0])
		else:
			spare -= 1
			if spare<0: return
	var need := 0
	var unavailable := 0
	var protected := []
	var wild: int = counts[joker] if joker>=0 else 0
	for first in starts:
		for t in range(first,first+3):
			if t!=joker and counts[t]:
				if counts[t]==1: protected.append(t)
			else:
				need += 1
				if not unseen[t]: unavailable += 1
	if unavailable>wild or need>wild+2: return
	var incentive := fan*value/(1.0+maxi(0,need-wild))
	for t in protected:
		patterns[t] = maxf(patterns[t],incentive)

func _read_table() -> void:
	# Opponents' counters, actual jokers after a private pledge and future
	# draws never enter this read. Discards are evidence, not safe tiles.
	for other in 4:
		if other==seat: continue
		var river: Array = game.rivers[other]
		var groups: Array = game.melds[other]
		var suits := [0,0,0,0]
		for m in groups:
			suits[m.tiles[0]/9] += 1
		var ready: bool = game.powers[other].get("listening",false)
		var revealed: bool = game.can_see_hand(seat,other)
		var self_only := false
		for id in game.cards_for(other):
			var block := Cards.trait_for(id,"self_draw_only")
			if not block.is_empty() and not block.has("if"): self_only = true
		if self_only: continue
		if revealed:
			for face in 34:
				if Scoring.completes(game.hands[other],groups,game.wildcard,face,false):
					_known_losses[face] = true
		var pressure := 0.35*groups.size()+minf(1.0,river.size()/13.0)
		if ready: pressure += 2.0
		if groups.size()>=3: threats += 1
		for t in 34:
			var weight := 0.2 if t>=27 else 0.45
			if t<27 and suits[t/9]>=2 and suits[t/9]+suits[3]==groups.size():
				weight += 1.3
			if t<27 and t%9 in range(2,7): weight += 0.15
			var occurrences := river.count(t)
			if occurrences>0:
				weight *= 0.45/(1+0.25*(occurrences-1))
				if river.rfind(t)>=river.size()-3: weight *= 0.65
			if t==game.wildcard: weight += 2.0
			danger[t] += pressure*weight*(0.35+0.16*unseen[t])
	for t in _known_losses: danger[t] = 120
	for t in risk_view.get("checked",[]): danger[t] = 0
	for t in risk_view.get("danger",[]): danger[t] = 120
	if protected_tile>=0: danger[protected_tile] = 0
	has_signals = threats>0 or late or Array(danger).max()>=3.8

func _routes(tiles: Array, groups: Array, visible: PackedInt32Array, stock: PackedInt32Array) -> Dictionary:
	var counts := Tiles.counts(tiles)
	var pool := stock
	if joker>=0 and counts[joker]+stock[joker]>4:
		# Transformations can create more than four physical jokers. The
		# bounded planner need only track four. Exact wins use the scorer.
		pool = stock.duplicate()
		pool[joker] = maxi(0,4-counts[joker])
	var chow := groups.any(func(m): return m.kind=="chow")
	return McrCalculator.bot_routes(counts,pool,visible,joker,groups.size(),chow)

func _potential(row: PackedInt64Array, tiles: Array, drop: int) -> float:
	var best := 0.0
	for edge in [Path.PAIRS,Path.PURE,Path.PUNGS,Path.MIXED,Path.SPECIAL]:
		var extra: int = row[edge]-row[0]
		if extra>2 or (late and extra>0) or row[edge]>6: continue
		var fan := 24.0 if edge in [Path.PAIRS,Path.PURE] else 6.0
		if edge==Path.SPECIAL:
			fan = 12.0
			if board_melds.is_empty():
				var kinds := {}
				for t in tiles:
					if t!=drop and (t>=27 or t%9 in [0,8]): kinds[t]=true
				if kinds.size()>=9: fan = 50.0
		var reach := minf(1.0,(_outs(row[edge+1])+2.0)/(row[edge]*2.5+1.0))
		best = maxf(best,fan*reach/(1.0+extra*1.5))
	return best

func _risk(face: int, cost: int) -> float:
	if face<0: return 0.0
	if danger[face]>=100:
		if risk_view.get("guard",0)>0 and face in risk_view.danger:
			return 0.5
		return 2000.0
	var pressure := 1.4 if cost==1 else minf(14.0,2.0+cost*1.5)
	if threats>0 and cost>=3: pressure *= 1.75
	return danger[face]*caution*pressure

func _score_route(row: PackedInt64Array, held: Array, face: int, first: int) -> Dictionary:
	var cost := int(row[0])
	var outs := _outs(row[1])
	var score := -78.0*cost*speed+minf(outs,55)*speed*(2.55 if cost==1 else 1.0)
	score += _potential(row,held,face)*value
	score -= _risk(face,cost)+_risk(first,cost)
	for tile: int in [first,face]:
		if tile<0: continue
		if tile==joker: score -= 28.0
		if line_finishes.has(tile): score += 1.0
		score -= patterns[tile]
		score -= 2.0*suited[tile/9]
		if marks.get("kind","")=="show_chow" and tile in marks.faces: score -= 5.0
		if rule.get("kind","")=="river_complement" and not marks.used and not late:
			for target: int in Technique.river_targets(game.rivers,seat,tile,game.wildcard):
				if target%9 in range(1,8) and held.has(target-1) and held.has(target+1):
					score += 5.0
				elif held.has(target):
					score += 2.0
	var drops := [] if face<0 else ([face] if first<0 else [first,face])
	return {"cost":cost,"outs":outs,"mask":row[1],"score":score,"tiles":drops}

func _options(held: Array, groups: Array, fixed_tiles: PackedInt32Array, first: int, free: bool) -> Array:
	var options := []
	var rows := _routes(held,groups,fixed_tiles,unseen)
	var locks: Array = game.powers[seat].locked_tiles
	for face: int in rows:
		if face>=0:
			if not free and locks.has(face) and held.count(face)<=locks.count(face): continue
			if first>=0 and face<first: continue
		options.append(_score_route(rows[face],held,face,first))
	return options

func _top(options: Array) -> Dictionary:
	var best := {"score":-INF,"cost":99,"outs":0,"mask":0,"tiles":[]}
	for row in options:
		if row.score>best.score: best=row
	return best

# Compare actual self-draw fan (including bonuses) on legal, still unseen
# waits. Sampling is deterministic and never advances the game's RNG.
func _draw_fan(kept: Array, face: int) -> int:
	var tiles := kept+[face]
	var result := Scoring.evaluate(tiles,board_melds,joker,face,Scoring.SELF_DRAW,
		posmod(seat-game.dealer,4),game.round_wind(),game.flowers[seat].size(),
		game.Effects.needs_divisions(game,seat))
	if result.is_empty(): return 0
	game.Effects.score(game,seat,result,tiles,face,true,maxi(0,game.wall.size()-4))
	return int(result.fan)

func _prospects(kept: Array, row: Dictionary) -> float:
	var draws := []
	for face in 34:
		if unseen[face] and row.mask & (1<<face):
			draws.append(face)
	if draws.is_empty(): return -15.0
	var win: bool = row.cost==1
	var samples := mini(draws.size(),6 if win else 3)
	var sum := 0.0
	var copies := 0
	for i in samples:
		var face: int = draws[(2*i+1)*draws.size()/(2*samples)]
		var gain := 0.0
		if win:
			# Large numbers of generated jokers require expensive exhaustive
			# substitution. The real win decision always uses the exact score.
			if kept.count(joker)+int(face==joker)>2: continue
			var fan := _draw_fan(kept,face)
			if fan>0:
				gain = minf(64,fan)*value
				if closing and gap>0 and 32+fan*4>gap: gain += 12
		else:
			var stock := unseen.duplicate()
			stock[face] -= 1
			var after := kept+[face]
			var routes := _routes(after,board_melds,fixed,stock)
			for drop in routes:
				if after.count(drop)<=game.powers[seat].locked_tiles.count(drop): continue
				var next: PackedInt64Array = routes[drop]
				if next[0]>=row.cost: continue
				var width := _outs(next[1])-int(bool(next[1] & (1<<face)))
				gain = maxf(gain,minf(width,32)*0.65-_risk(drop,next[0])*0.25)
		sum += gain*unseen[face]
		copies += unseen[face]
	return sum/copies if copies else 0.0

func _best(tiles: Array) -> Dictionary:
	if tiles==hand and not _choice.is_empty(): return _choice
	var options := []
	if game.double_draws.is_empty():
		options = _options(tiles,board_melds,fixed,-1,game.meld_discard)
	else:
		var seen := {}
		for face in tiles:
			if seen.has(face) or (not game.meld_discard and tiles.count(face)<=game.powers[seat].locked_tiles.count(face)): continue
			seen[face] = true
			var rest := tiles.duplicate()
			rest.erase(face)
			options.append_array(_options(rest,board_melds,fixed,face,game.meld_discard))
	if tiles==hand and not options.is_empty():
		options.sort_custom(func(a,b): return a.score>b.score)
		var best: Dictionary = options.front()
		var bound: float = best.score-22.0
		for i in mini(3,options.size()):
			var row: Dictionary = options[i]
			if row.cost>2 or row.score<bound or game.wall.size()<=3: continue
			var kept := tiles.duplicate()
			for t in row.tiles: kept.erase(t)
			row.score += _prospects(kept,row)
		_choice = _top(options)
		return _choice
	return _top(options)

# Used by the shared character planner when predicting a future exposed chow.
func _route(held: Array, first := -1, chow := -1) -> Dictionary:
	if chow<0:
		return _top(_options(held,board_melds,fixed,first,game.meld_discard))
	var group := {"kind":"chow","tiles":[chow,chow+1,chow+2]}
	return _after_meld(held,group)

func discards() -> Array:
	var best := _best(hand)
	if best.tiles.is_empty():
		# A mod can generate more jokers than the bounded route planner
		# represents. Prefer discarding a legal natural tile in that case.
		var allowed: Array = game.Decisions.playable(game,seat)
		allowed.sort_custom(func(a,b): return (a!=joker and b==joker) or (a!=joker and b!=joker and danger[a]<danger[b]))
		return allowed.slice(0,1 if game.double_draws.is_empty() else 2)
	return best.tiles.duplicate()

# A prediction declares a locked hand. Keep playing freely when it would
# forfeit a likely extra draw choice or a usable edit on the next turns.
func _keep_draw_options() -> bool:
	if game.wall.size()<4 or game.has_ability(seat,"winning_draw"): return false
	var turns := mini(3,game.wall.size()/4)
	for id in game.cards_for(seat):
		var peek := Cards.trait_for(id,"reorder")
		if not peek.is_empty() and not peek.has("if"): return true
		var swap := Cards.trait_for(id,"final_exchange")
		if not swap.is_empty():
			var delay: int = swap.draw-game.powers[seat].active_draws
			if delay>0 and delay<=turns: return true
		if Cards.ITEMS.has(id):
			var wait: int = game.item_wait(seat,id)
			if wait>=0 and wait<=turns: return true
	return threats>0 and (leading or _choice.outs<=4)

func play(prefer_listen: bool) -> Dictionary:
	var tiles := discards()
	var data := {"tiles":tiles,"skill":{},"listen":prefer_listen}
	if rule.get("kind")=="predict_wait" and not marks.used:
		if _choice.get("cost",99)!=1 or _keep_draw_options():
			data.listen = false
			return data
	if not rule.is_empty():
		data = choose(tiles,prefer_listen)
	# Reporting a wait locks every future draw. Never force an unrelated
	# discard just to qualify for a listening bonus.
	if data.listen and data.skill.is_empty():
		var ordered: Array = tiles.duplicate()
		ordered.sort()
		data.listen = prefer_listen and _choice.get("cost",99)==1 and game.listen_discards(seat).has(ordered)
	return data

func _predict(data: Dictionary, best: Dictionary) -> Dictionary:
	var ordered: Array = best.tiles.duplicate()
	ordered.sort()
	var matching: Array = data.groups.filter(func(row): return row.tiles==ordered)
	return super({"groups":matching},best)

func _after_meld(held: Array, group: Dictionary) -> Dictionary:
	var after := board_melds.duplicate()
	var counts := fixed.duplicate()
	if group.kind=="added":
		counts[group.tiles[0]]+=1
		for i in after.size():
			if after[i].kind=="pung" and group.tiles[0]==after[i].tiles[0]:
				after[i]=group
				break
	else:
		after.append(group)
		for t in group.tiles: counts[t]+=1
	return _top(_options(held,after,counts,-1,true))

func _meld_bonus(kind: String, face: int) -> float:
	var total := 0.0
	var info := {"tile":face,"meld_kind":kind,"source":game.turn}
	var event := "on_"+kind if kind in ["chow","pung"] else "on_kong"
	for id in game.cards_for(seat):
		for e in Cards.hooks(id,event)+Cards.hooks(id,"on_meld"):
			if not game.Effects.matches(game,seat,e.get("if",{}),info,id): continue
			match e.action:
				"add_bonus": total += (face%9+1 if e.value is String else int(e.value))*2.0
				"choose_wildcard":
					if joker>=0 and not game.powers[seat].converted_after_pung: total += 74.0
				"random_wildcard":
					if joker>=0: total += 38.0
				"prepare": total += 14.0
	return minf(90.0,total)

func claim(options: Array) -> Dictionary:
	var best := {}
	var fan := 0
	var lock := {}
	for option in options:
		if option.kind=="win":
			var points: int = game._score(seat,option.get("tile",game.offered)).fan
			if points>fan and game.bot_accepts_win(seat,game.turn,points):
				best = option
				fan = points
		elif option.kind=="pass_lock" and game.wall.size()>=9:
			lock = option
	if fan: return best
	if not lock.is_empty(): return lock
	if game.rob_kong or game.listening(seat): return {}
	var base := _top(_options(hand,board_melds,fixed,-1,true))
	var target: float = base.score
	for option in options:
		if option.kind not in ["chow","pung","kong"]: continue
		var face: int = option.get("tile",game.offered)
		var kind: String = option.kind
		var group := {"kind":kind,"tiles":[face,face,face]}
		if kind=="chow": group.tiles=[option.first,option.first+1,option.first+2]
		if kind=="kong": group.tiles.append(face)
		var held := hand.duplicate()
		var taken: Array = group.tiles.duplicate()
		taken.erase(face)
		for t in taken: held.erase(t)
		var result := _after_meld(held,group)
		if result.cost>base.cost: continue
		var rating: float = result.score+_meld_bonus(kind,face)+style.open
		rating -= open_cost*value+6.0
		if kind=="kong": rating += 18.0
		if kind=="chow" and Technique.matches_chow(game,seat,face,option.first): rating += 2*rule.value+6
		if face==joker: rating -= 5.0
		if rating>target:
			best = option
			target = rating
	return best

func kongs(options: Array) -> Array:
	var prior := _best(hand)
	var best := []
	var target: float = prior.score
	for option in options:
		var face: int = option.tile
		if face==joker: continue
		var held := hand.duplicate()
		var concealed: bool = option.kind=="concealed"
		for i in (4 if concealed else 1): held.erase(face)
		var result := _after_meld(held,{"kind":option.kind,"tiles":[face,face,face,face]})
		if result.cost>prior.cost: continue
		var rating: float = result.score+_meld_bonus(option.kind,face)+(20 if concealed else 13)
		if not concealed: rating -= _risk(face,result.cost)
		if rating>target:
			target = rating
			best = [option]
	return best
