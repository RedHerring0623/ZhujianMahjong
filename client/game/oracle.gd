extends RefCounted

const Tiles = preload("res://game/tiles.gd")
const SAMPLES := 24

# Everything the estimator can see is passed explicitly. Never copy the live
# wall, hidden hands, or match RNG into a hypothetical round.
static func recommend(state: Dictionary, round_script: Script) -> Array:
	var seat: int = state.seat
	var unseen := PackedInt32Array()
	unseen.resize(34)
	unseen.fill(4)
	var fixed := PackedInt32Array()
	fixed.resize(34)
	var has_chow := false
	for who in range(4):
		for tile in state.visible[who] + state.rivers[who]:
			unseen[tile] = maxi(0, unseen[tile]-1)
		for meld in state.melds[who]:
			if who == seat and meld.kind == "chow":
				has_chow = true
			for tile in meld.tiles:
				unseen[tile] = maxi(0, unseen[tile]-1)
				if who == seat:
					fixed[tile] += 1
	var hand: Array = state.visible[seat]
	var playable := hand.duplicate()
	for locked in state.get("locks",[]):
		playable.erase(locked)
	var paired: bool = state.get("paired",false)
	var first_faces := [-1]
	if paired:
		first_faces.clear()
		for tile in playable:
			if tile not in first_faces:
				first_faces.append(tile)
	var drops := []
	var routes := []
	var retained := []
	for first in first_faces:
		var remaining := hand.duplicate()
		var legal := playable.duplicate()
		if paired:
			remaining.erase(first)
			legal.erase(first)
		var choices := McrCalculator.discard_routes(Tiles.counts(remaining),unseen,fixed,state.get("scoring_joker",state.joker),state.melds[seat].size(),has_chow)
		for last in choices:
			if last not in legal or (paired and last < first):
				continue
			drops.append([first,last] if paired else [last])
			routes.append(choices[last])
			var kept := remaining.duplicate()
			kept.erase(last)
			retained.append(kept)
	if routes.is_empty():
		return []
	var population := []
	for tile in range(34):
		for copy in range(unseen[tile]):
			population.append(tile)
	var flowers := []
	for tile in range(34,42):
		if not state.seen_flowers.has(tile):
			flowers.append(tile)
	var progress := PackedFloat64Array()
	var wins := PackedFloat64Array()
	var losses := PackedInt32Array()
	var known_loss := PackedByteArray()
	progress.resize(routes.size())
	wins.resize(routes.size())
	losses.resize(routes.size())
	known_loss.resize(routes.size())
	var sampler := RandomNumberGenerator.new()
	sampler.seed = hash([seat,state.dealer,state.number,state.joker,state.visible[seat]])
	for trial in range(SAMPLES):
		var sim = round_script.new()
		sim.rng.seed = sampler.randi()
		sim.wildcard = state.joker
		sim.dealer = state.dealer
		sim.number = state.number
		sim.melds = state.melds
		sim.rivers = state.rivers.duplicate(true)
		var bag := population.duplicate()
		_shuffle(bag,sampler)
		for who in range(4):
			sim.augment_pools[who] = state.cards[who]
			sim.hands[who] = state.visible[who].duplicate()
			if who != seat and sim.hands[who].is_empty():
				for i in range(mini(state.counts[who],bag.size())):
					sim.hands[who].append(bag.pop_back())
		bag.append_array(flowers)
		_shuffle(bag,sampler)
		# Generated/transformed tiles can make the four-copy prior disagree
		# with the public wall length. Never fill this gap from the live wall.
		sim.wall = bag.slice(0,mini(bag.size(),state.wall_size))
		var dangerous_faces := {}
		var known_faces := {}
		for face in playable:
			if dangerous_faces.has(face):
				continue
			dangerous_faces[face] = false
			sim.rivers[seat].append(face)
			for who in range(4):
				if who != seat and not sim._score(who,face).is_empty():
					dangerous_faces[face] = true
					if not state.visible[who].is_empty():
						known_faces[face] = true
			sim.rivers[seat].pop_back()
		var danger := PackedByteArray()
		danger.resize(routes.size())
		for drop in range(routes.size()):
			for face in drops[drop]:
				if dangerous_faces[face]:
					danger[drop] = 1
				if known_faces.has(face):
					known_loss[drop] = 1
			losses[drop] += danger[drop]
		# Project one uninterrupted rotation. Share the same opponent draws
		# and discards across alternatives. The final own draw is integrated
		# over the remaining wall rather than sampling just one tile.
		var resolved := danger.duplicate()
		var interrupted := false
		for offset in range(1,4):
			var who := (seat+offset)%4
			sim._draw(who)
			if sim.drawn < 0 or sim.can_self_win():
				interrupted = true
				break
			var offered: int = sim.bot_discard()
			sim.discard(offered)
			for drop in range(routes.size()):
				if not state.get("may_win",true) or sim.has_ability(seat,"self_draw_only") or resolved[drop] or routes[drop][0] != 1 or not (routes[drop][1] & (1 << offered)):
					continue
				sim.rivers[seat].append(offered)
				var score: Dictionary = sim.Scoring.evaluate(retained[drop]+[offered],sim.melds[seat],state.get("scoring_joker",state.joker),offered)
				sim.rivers[seat].pop_back()
				if not score.is_empty():
					wins[drop] += 1.0
					resolved[drop] = 1
		var stock := PackedInt32Array()
		stock.resize(34)
		var total := 0
		for tile in sim.wall:
			if tile < 34:
				stock[tile] += 1
				total += 1
		if not interrupted and total > 0:
			for drop in range(routes.size()):
				if resolved[drop]:
					continue
				var outs: int = routes[drop][1]
				var copies := 0
				for t in range(34):
					if outs & (1 << t):
						copies += stock[t]
				progress[drop] += float(copies)/total
				if routes[drop][0] == 1:
					wins[drop] += float(copies)/total

	var best := []
	var result := []
	for drop in range(routes.size()):
		var rank := [-int(known_loss[drop])]
		rank.append(roundi(wins[drop]*1000000))
		if state.wall_size > 3:
			rank.append(-int(routes[drop][0]))
			rank.append(roundi(progress[drop]*1000000))
		rank.append(-losses[drop])
		if best.is_empty() or best < rank:
			best = rank
			result = drops[drop].duplicate()
		elif best == rank and not paired:
			result.append(drops[drop][0])
	return result

static func _shuffle(bag: Array, rng: RandomNumberGenerator) -> void:
	for i in range(bag.size()-1,0,-1):
		var j := rng.randi_range(0,i)
		var tile: int = bag[i]
		bag[i] = bag[j]
		bag[j] = tile
