extends RefCounted

const Cards = preload("res://game/augments.gd")
const Effects = preload("res://game/augments/effects.gd")
const Tiles = preload("res://game/tiles.gd")

# Active-draw hooks have a fixed order so selecting cards in the opposite
# order cannot change whether the player can reorder or exchange.
static func before_draw(g, seat: int) -> bool:
	Effects.emit(g,seat,"before_draw")
	if g.has_ability(seat,"bench"):
		g._roll_bench(seat)
	var card: int = g.ability(seat,"final_exchange")
	var p: Dictionary = g.powers[seat]
	if card and p.active_draws == Cards.trait_for(card,"final_exchange").draw:
		for i in Cards.trait_for(card,"final_exchange").count:
			var face: int = g._take_tile(seat,false)
			if face < 0:
				break
			p.exchange_pool.append(face)
		if not p.exchange_pool.is_empty():
			g.drawn = -1
			g.effect_seat = seat
			g.effect_card = card
			g.phase = g.Phase.EXCHANGE
			var label := "%s · 展开 %d 张" % [Cards.CARDS[card].title,p.exchange_pool.size()]
			g.augment_triggered.emit(seat,card,label,[],p.exchange_pool.duplicate())
			if g.listening(seat):
				g.exchange_pick(0)
				g.finish_exchange()
			return true
	var reorder: int = g.ability(seat,"reorder")
	if reorder and not g.listening(seat) and g.wall.size()>1 and Effects.matches(g,seat,Cards.trait_for(reorder,"reorder").get("if",{}),{},reorder):
		g.drawn = -1
		g.phase = g.Phase.STARGAZE
		return true
	return false

static func plan(g, seat: int, supplement: bool) -> Dictionary:
	var fixed: bool = supplement or (g.phase==g.Phase.STARGAZE and Cards.trait_for(g.ability(seat,"reorder"),"reorder").get("take_first",false))
	var growth: int = 0 if fixed else g.ability(seat,"majority_draw")
	if growth and int(g.powers[seat].active_draws) > Cards.trait_for(growth,"majority_draw").draws:
		growth = 0
	return {"growth":growth,"guided":0 if fixed else g.ability(seat,"guided_draw"),
		"reserve":fixed and not supplement and Cards.trait_for(g.ability(seat,"reorder"),"reorder").count==2,
		"count":2 if not supplement and (g.has_ability(seat,"double_draw") or g.powers[seat].active_draws<=g.powers[seat].get("lock_until",-1)) else 1}

# Once per round. Consider physical copies, not just distinct winning faces.
# The successful draw bypasses guidance for the first tile only.
static func winning_index(g, seat: int) -> int:
	var card: int = g.ability(seat,"winning_draw")
	if not card or not g.listening(seat):
		return -1
	var p: Dictionary = g.powers[seat]
	var e := Cards.trait_for(card,"winning_draw")
	if p.listen_draw<0 or p.active_draws-p.listen_draw!=e.draw or Effects.spent(p,card,e)>0:
		return -1
	Effects.consume(p,card,{"index":e.index,"limit":1})
	var possible := {}
	var indices := []
	for i in g.wall.size():
		var face: int = g.wall[i]
		if face>=34 or replacement_card(g,seat,face):
			continue
		if not possible.has(face):
			possible[face] = g.Scoring.completes(g.hands[seat],g.melds[seat],g.scoring_wildcard(seat),face,true)
		if possible[face]:
			indices.append(i)
	return -1 if indices.is_empty() else indices[g.rng.randi_range(0,indices.size()-1)]

static func after_draw(g, seat: int, pickup: Array, plan_data: Dictionary, supplement: bool) -> void:
	for id in [plan_data.growth,plan_data.guided if g.last_guided_pool < 6 else 0]:
		if id:
			g.augment_triggered.emit(seat,id,Cards.CARDS[id].title+" · 摸牌",[],pickup)
	Effects.emit(g,seat,"after_draw",{"tile":pickup[0],"tiles":pickup,"supplement":supplement})

static func take_growth(g, seat: int, index: int, guided := false) -> int:
	var counts := [0, 0, 0, 0]
	for tile: int in g.hands[seat]:
		counts[tile / 9] += 1
	var most: int = counts.max()
	var candidates := []
	for i in range(g.wall.size()):
		var face: int = g.wall[i]
		if face < 34 and counts[face / 9] == most:
			candidates.append(i)
	if not candidates.is_empty():
		if guided and select_guided(g,seat,index,candidates):
			return g.wall.pop_at(index)
		var source: int = candidates[g.rng.randi_range(0, candidates.size()-1)]
		var face: int = g.wall[source]
		g.wall[source] = g.wall[index]
		g.wall.remove_at(index)
		return face
	# Depleted suits still grant the promised draw as an external tile.
	var faces := []
	for face in range(34):
		if counts[face / 9] == most:
			faces.append(face)
	return faces[g.rng.randi_range(0, faces.size()-1)]

static func replace_hand_suits(g, seat: int, indices: Array) -> Array:
	var changes := {}
	for i in indices:
		var before: int = g.hands[seat][i]
		var card := replacement_card(g,seat,before)
		if card == Cards.Id.NONE:
			continue
		var after := replace_suit(g,seat,before)
		g._replace_hand_tile(seat,i,after)
		if not changes.has(card):
			changes[card] = [card,[],[]]
		changes[card][1].append(before)
		changes[card][2].append(after)
	return changes.values()

static func replacement_card(g, seat: int, face: int) -> int:
	for card in g.cards_for(seat):
		if Cards.REPLACED_SUITS.get(card,-1) == face / 9:
			return card
	return Cards.Id.NONE

static func replace_suit(g, seat: int, face: int) -> int:
	if replacement_card(g,seat,face) == Cards.Id.NONE:
		return face
	var options := []
	for candidate in range(34):
		if replacement_card(g,seat,candidate) == Cards.Id.NONE and candidate != g.wildcard:
			options.append(candidate)
	return options[g.rng.randi_range(0, options.size()-1)]

static func select_guided(g, seat: int, index: int, candidates_in_wall := []) -> bool:
	var stock := PackedInt32Array()
	stock.resize(34)
	for face: int in g.wall:
		if face < 34:
			stock[face] += 1
	var fixed := PackedInt32Array()
	fixed.resize(34)
	var has_chow := false
	for meld in g.melds[seat]:
		has_chow = has_chow or meld.kind == "chow"
		for face: int in meld.tiles:
			fixed[face] += 1
	var classes = McrCalculator.guided_pools(Tiles.counts(g.hands[seat]), stock, fixed, g.scoring_wildcard(seat), g.melds[seat].size(), has_chow)
	var pools := [[], [], [], [], [], []]
	var shaping := [[], [], [], [], [], []]
	var has_shaping := false
	for face in range(classes.size()):
		if stock[face] and (classes[face] & 7) == 3:
			if g._score_hand(seat, g.hands[seat]+[face], face, -1, g.ScoreMode.CHECK, g.wall.size()-1).is_empty():
				classes[face] = 6
	for i in (range(g.wall.size()) if candidates_in_wall.is_empty() else candidates_in_wall):
		var face: int = g.wall[i]
		if face < classes.size():
			var pool: int = classes[face] & 7
			if pool < pools.size():
				pools[pool].append(i)
			if pool < 3 and (classes[face] & 8) == 0:
				shaping[pool].append(i)
				has_shaping = true
	g.last_guided_pool = 6
	# Derive an independent roll from checkpointed state. Sampling the ability
	# should not consume the random numbers used by the discard bot.
	var draw_rng := RandomNumberGenerator.new()
	draw_rng.seed = g.rng.state ^ (g.powers[seat].active_draws << 8) ^ seat
	var available := 0
	for i in range(4):
		if not pools[i].is_empty():
			available |= 1 << i
	var held_pace = g.guided_hold_percent > 0 and has_shaping and draw_rng.randi_range(1,100) <= g.guided_hold_percent
	if held_pace:
		pools = shaping
	var total := 0
	for i in range(4):
		if not pools[i].is_empty():
			total += int(g.guided_weights[i])
	if total:
		var roll = draw_rng.randi_range(1, total)
		for i in range(4):
			if not pools[i].is_empty():
				roll -= int(g.guided_weights[i])
				if roll <= 0:
					g.last_guided_pool = i
					break
	elif not pools[4].is_empty():
		g.last_guided_pool = 4
	elif not pools[5].is_empty():
		g.last_guided_pool = 5
	if g.last_guided_pool < 6:
		var candidates: Array = pools[g.last_guided_pool]
		var source: int = candidates[draw_rng.randi_range(0, candidates.size()-1)]
		var original: int = g.wall[index]
		g.wall[index] = g.wall[source]
		g.wall[source] = original
	g.guided_draw_selected.emit(seat, g.last_guided_pool, available, held_pace)
	return g.last_guided_pool < 6

static func wall_preview(g) -> Array:
	if g.phase != g.Phase.STARGAZE:
		return []
	var top = g.wall.slice(maxi(0, g.wall.size() - Cards.trait_for(g.ability(g.turn,"reorder"),"reorder").get("count",5)))
	top.reverse()
	return top

# Positions, rather than faces, distinguish equal tiles and keep the rest of the wall private.
static func confirm_stargaze(g, order: Array) -> bool:
	var top := wall_preview(g)
	if top.is_empty() or order.size() != top.size() or not g._contains_tiles(range(top.size()), order):
		return false
	for i in range(order.size()):
		g.wall[g.wall.size() - 1 - i] = top[order[i]]
	g._perform_draw(g.turn, false)
	return true
