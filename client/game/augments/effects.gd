extends RefCounted

const Cards = preload("res://game/augments.gd")
const Scoring = preload("res://game/scoring.gd")
const Item = preload("res://game/augments/item.gd")

static func _fresh(amount := 0) -> Dictionary:
	return {"match_bonus":amount,"round_bonus":0,"counts":{},"seen":{},"counters":{}}

# Private state lives in the referee checkpoint. The original bonus/bench fields
# stay readable for old saves and for legacy single-card table controls.
static func power(card: int, previous := {}) -> Dictionary:
	var carried := {}
	var total := 0
	for id in previous.get("abilities",{}):
		var amount: int = previous.abilities[id].get("match_bonus",0)
		carried[id] = _fresh(amount)
		var scopes: Dictionary = Cards.CARDS.get(id,{}).get("counters",{})
		for name in previous.abilities[id].get("counters",{}):
			if scopes.get(name) == "match":
				carried[id].counters[name] = previous.abilities[id].counters[name]
		total += amount
	return {"augment":card,"active_draws":0,"dance_finished":false,"dance_can_self_draw":false,
		"exchange_pool":[],"bench":[-1,-1],"locked_tiles":[],"converted_after_pung":false,
		"bonus":total,"abilities":carried,"item_wait":0,"item_waits":{},"probes":[],"inspected":[],"guarded":[],
		"listen_draw":-1,"active_pickup":false,"picks":{}}

static func restore(power_data: Dictionary, cards: Array) -> void:
	power_data.merge({"probes":[],"inspected":[],"guarded":[],"listen_draw":-1,"active_pickup":false,"picks":{}})
	if not power_data.has("bonus"):
		power_data.bonus = 0
	if not power_data.has("abilities"):
		power_data.abilities = {}
		for card in cards:
			var bonus: int = power_data.bonus if Cards.has(card,"add_bonus") else 0
			power_data.abilities[card] = _fresh()
			power_data.abilities[card].round_bonus = bonus
	for state in power_data.abilities.values():
		state.merge({"seen":{},"counters":{}})
	# Early versions stored a spent spatula as -1 instead of a cooldown.
	if Cards.item_kind(power_data.augment) == "suit" and power_data.get("item_wait",0) < 0:
		power_data.item_wait = Cards.trait_for(power_data.augment,"item").cooldown
	for id in power_data.get("item_waits",{}):
		if Cards.item_kind(id) == "suit" and power_data.item_waits[id] < 0:
			power_data.item_waits[id] = Cards.trait_for(id,"item").cooldown

static func bonus_for(p: Dictionary, card: int) -> int:
	if not Cards.has(card,"add_bonus") and not Cards.has(card,"collect_lines"):
		return 0
	var state: Dictionary = p.get("abilities",{}).get(card,{})
	return int(p.get("bonus",0)) if state.is_empty() else state.round_bonus+state.match_bonus

static func counter(p: Dictionary, card: int, name: String) -> int:
	return p.get("abilities",{}).get(card,{}).get("counters",{}).get(name,0)

static func _state(p: Dictionary, card: int) -> Dictionary:
	if not p.abilities.has(card):
		p.abilities[card] = _fresh()
	return p.abilities[card]

static func spent(p: Dictionary, card: int, e: Dictionary) -> int:
	return p.get("abilities",{}).get(card,{}).get("counts",{}).get(e.index,0)

# Availability is queried by bots, the UI and the referee. Only a confirmed
# action consumes its resources. Negative status values are never saved as waits.
static func item_status(g, seat: int, card: int, wait: int) -> int:
	var item := Cards.trait_for(card,"item")
	if item.is_empty():
		return wait
	var p: Dictionary = g.powers[seat]
	if item.has("limit") and spent(p,card,item) >= item.limit:
		return -1
	if wait > 0:
		return wait
	if not affordable(g,seat,card,item):
		return -2
	if item.kind=="choice" and available_modes(g,seat,card,item).is_empty():
		return -2
	if item.kind == "echo" and Item.last(g.rivers[seat]) in [-1,g.wildcard]:
		return -2
	if item.get("drawn_only",false) and not p.active_pickup:
		return -2
	return wait

static func available_modes(g, seat: int, card: int, item: Dictionary) -> Array:
	var modes := []
	for kind in item.modes:
		var mode := {"if":item.get("mode_if",{}).get(kind,{}),"cost":item.get("mode_cost",{}).get(kind,{})}
		if affordable(g,seat,card,mode):
			modes.append(kind)
	return modes

static func affordable(g, seat: int, card: int, effect: Dictionary) -> bool:
	if not matches(g,seat,effect.get("if",{}),{},card):
		return false
	for name in effect.get("cost",{}):
		if counter(g.powers[seat],card,name) < effect.cost[name]:
			return false
	return true

static func used_targets(p: Dictionary, card: int, e: Dictionary) -> Array:
	return p.get("abilities",{}).get(card,{}).get("seen",{}).get(e.index,{}).keys()

static func mark_target(p: Dictionary, card: int, e: Dictionary, face: int) -> void:
	var state := _state(p,card)
	if not state.seen.has(e.index):
		state.seen[e.index] = {}
	state.seen[e.index][face] = true

static func consume(p: Dictionary, card: int, effect: Dictionary) -> void:
	var state := _state(p,card)
	if effect.has("limit"):
		state.counts[effect.index] = spent(p,card,effect)+1
	for name in effect.get("cost",{}):
		state.counters[name] -= int(effect.cost[name])

static func progress(g, seat: int) -> Dictionary:
	var owned: Array = g.cards_for(seat)
	var result := progress_for(owned,g.powers[seat])
	for id in owned:
		var notice := claim_notice(g,seat,id)
		if not notice.is_empty():
			var key := str(id)
			result[key] = result[key]+" · "+notice if result.has(key) else notice
	return result

# Older official servers sent bonus and active_draws on the private board.
# Reuse the same presentation for those snapshots without exposing other seats.
static func progress_for(owned, p: Dictionary) -> Dictionary:
	var result := {}
	for id in owned:
		if not Cards.CARDS.has(id):
			continue
		var lines := PackedStringArray()
		var ability: Dictionary = p.get("abilities",{}).get(id,{})
		if Cards.has(id,"pass_lock"):
			if p.has("lock_until"):
				lines.append("锁手 · 双摸还剩 %d 次"%maxi(0,p.lock_until-p.active_draws))
			elif p.get("lock_offered",false):
				lines.append("已过锁手机会")
		if ability.has("accepted"):
			lines.append("已"+Cards.trait_for(id,"pledge").name if ability.accepted else "已放弃")
		var draws: int = p.get("active_draws",0)
		if Cards.trait_for(id,"reorder").get("if",{}).has("draw_in"):
			lines.append("已主动摸牌 %d 次"%draws)
		for rule in Cards.hooks(id,"on_win"):
			var condition: Dictionary = rule.get("if",{})
			if condition.has("accepted") and ability.get("accepted")!=condition.accepted: continue
			if condition.has("draw_lt"):
				var limit := int(condition.draw_lt)-1
				lines.append("主动摸牌 %d / %d"%[draws,limit] if draws<=limit else "已过第 %d 摸"%limit)
				break
			if condition.has("passed_draw_lt") and p.get("last_discard_draw",0)<condition.passed_draw_lt:
				lines.append("主动摸牌 %d / %d"%[draws,condition.passed_draw_lt])
				break
		if p.get("picks",{}).has(id):
			var selected: int = p.picks[id]
			lines.append("已选"+(["万","筒","条"][selected] if selected<3 else ["春","夏","秋","冬"][selected-34]))
		if Cards.has(id,"final_exchange"):
			lines.append("已停摸" if p.get("dance_finished",false) else "%s %d / %d 摸" % [Cards.CARDS[id].title,p.get("active_draws",0),Cards.trait_for(id,"final_exchange").draw])
		var collection := Cards.trait_for(id,"collect_lines")
		if Cards.has(id,"add_bonus") or not collection.is_empty():
			lines.append("累计 +%d 番" % bonus_for(p,id))
		if not collection.is_empty():
			var values := used_targets(p,id,collection)
			values.sort()
			var marks := PackedStringArray()
			for value in values:
				marks.append(str(value%9+1)+(["万","筒","条"][value/9] if collection.get("same_suit",false) else ""))
			if not marks.is_empty():
				lines.append("已打 "+" ".join(marks))
		for action in ["item","withdraw_listen","risk"]:
			var e := Cards.trait_for(id,action)
			if e.has("limit"):
				var label := "横放" if action=="risk" else ("撤听" if action=="withdraw_listen" else "可用")
				lines.append("%s %d 次" % [label,e.limit-spent(p,id,e)])
		if Cards.has(id,"winning_draw") and p.get("listening",false):
			var draw := Cards.trait_for(id,"winning_draw")
			var left: int = draw.draw-(p.get("active_draws",0)-p.get("listen_draw",0))
			lines.append("还需 %d 摸"%left if left>0 and not spent(p,id,draw) else "已触发")
		for name in Cards.CARDS[id].counters:
			lines.append("%s %d" % [name,counter(p,id,name)])
		var chow := Cards.trait_for(id,"chow_from")
		if chow.has("limit"):
			lines.append("跨位吃牌剩 %d 次" % (chow.limit-spent(p,id,chow)))
		if not lines.is_empty():
			result[str(id)] = " · ".join(lines)
	return result

static func allowed_suits(g, seat: int) -> Array:
	var suits := [0,1,2]
	for card in g.cards_for(seat):
		if Cards.REPLACED_SUITS.has(card):
			suits.erase(Cards.REPLACED_SUITS[card])
	return suits

static func _pairs(g, seat: int, e: Dictionary) -> Array:
	var faces := range(34)
	var pattern: String = e.get("pattern","")
	var result := []
	if pattern == "same_rank":
		var ranks := range(9)
		if g.wildcard >= 0 and g.wildcard < 27:
			ranks.erase(g.wildcard%9)
		var r: int = ranks[g.rng.randi_range(0,ranks.size()-1)]
		faces = [r,r+9,r+18]
	elif pattern == "consecutive":
		var base: int = g.powers[seat].pair_suit*9
		var starts := []
		for i in range(base,base+10-e.count):
			if g.wildcard < i or g.wildcard >= i+e.count:
				starts.append(i)
		var first: int = starts[g.rng.randi_range(0,starts.size()-1)]
		faces = range(first,first+e.count)
	elif pattern == "natural":
		var suits := allowed_suits(g,seat)
		faces = faces.filter(func(f): return f!=g.wildcard and (f>=27 or f/9 in suits))
	for i in e.count:
		var face: int = faces.pop_front() if pattern in ["same_rank","consecutive"] else faces.pop_at(g.rng.randi_range(0,faces.size()-1))
		result.append_array([face,face])
	return result

static func opening(g, carried: Array, gifts: Array, events: Array) -> void:
	for seat in range(4):
		var p: Dictionary = g.powers[seat]
		for card in g.cards_for(seat):
			if not p.abilities.has(card):
				p.abilities[card] = _fresh()
				p.abilities[card].acquired = g.number
				_run(g,seat,card,"on_acquire",{})
			_run(g,seat,card,"on_round_start",{})
			var generated := []
			if Cards.has(card,"carry"):
				generated.append_array(carried[seat])
			for e in Cards.hooks(card,"on_opening"):
				if not matches(g,seat,e.get("if",{}),{},card):
					continue
				var group := []
				match e.action:
					"pick":
						for rank in e.get("ranks",[]):
							group.append(p.picks[card]*9+int(rank)-1)
					"give_tiles":
						for tile in e.tiles:
							if tile is String:
								group.append(g.wildcard if tile=="wildcard" else 27+posmod(seat-g.dealer,4))
							else:
								group.append(int(tile))
					"give_set":
						var face: int = g.rng.randi_range(0,33)
						for i in e.count:
							group.append(face)
					"give_pairs":
						group = _pairs(g,seat,e)
					"give_suit":
						var first: int = e.suit*9
						for i in e.count:
							group.append(g.rng.randi_range(first,first+8))
						if e.get("lock",false):
							p.locked_tiles.append_array(group)
				gifts[seat].append_array(group)
				generated.append_array(group)
			if not generated.is_empty():
				events[seat].append([card,[],generated])
			for e in Cards.hooks(card,"after_deal"):
				if e.action in ["exchange","reforge"] and matches(g,seat,e.get("if",{}),{},card):
					g.opening_queue.append([seat,card])
	# All normal opening exchanges precede any paid opening edits.
	for seat in 4:
		for card in g.cards_for(seat):
			if Cards.has(card,"prepare"):
				g.opening_queue.append([seat,card,"prepare"])
	# The owner sees the fully adjusted hand before making a binding decision.
	for seat in 4:
		for card in g.cards_for(seat):
			if Cards.has(card,"pledge"):
				g.opening_queue.append([seat,card,"pledge"])

static func _higher_scores(g, seat: int) -> int:
	return g.opening_scores.filter(func(n): return n>g.opening_scores[seat]).size()

static func _tile_kind(tile: int, kind: String) -> bool:
	match kind:
		"number": return tile>=0 and tile<27
		"wind": return tile>=27 and tile<31
		"dragon": return tile>=31 and tile<34
		"honor": return tile>=27 and tile<34
		"orphan": return tile>=0 and tile<34 and (tile>=27 or tile%9 in [0,8])
	return false

static func closed(g, seat: int) -> bool:
	return g.melds[seat].all(func(group): return group.kind=="concealed")

static func matches(g, seat: int, conditions: Dictionary, info: Dictionary, card: int) -> bool:
	for key in conditions:
		var value = conditions[key]
		match key:
			"counter_gte","counter_lt":
				for name in value:
					if (counter(g.powers[seat],card,name) >= value[name]) != (key=="counter_gte"):
						return false
			"accepted":
				if g.powers[seat].abilities.get(card,{}).get("accepted")!=value: return false
			"passed_draw_gte":
				if info.get("passed_draw",g.powers[seat].get("last_discard_draw",0))<value: return false
			"passed_draw_lt":
				if info.get("passed_draw",g.powers[seat].get("last_discard_draw",0))>=value: return false
			"chosen_suit":
				if (int(info.tile)/9==g.powers[seat].picks.get(card,-1))!=value: return false
			"chosen_flush":
				if (info.flush==g.powers[seat].picks.get(card,-2))!=value: return false
			"chosen_flower":
				if (info.flower==g.powers[seat].picks.get(card,-1))!=value: return false
			"fan_any":
				if not value.any(func(name): return info.fans.has(name)): return false
			"fan_all":
				if not value.all(func(name): return info.fans.has(name)): return false
			"wildcards_gte":
				if info.wildcards < value: return false
			"wildcards_lt":
				if info.wildcards >= value: return false
			"closed":
				if closed(g,seat) != value: return false
			"higher_scores":
				if _higher_scores(g,seat)!=value: return false
			"tier_count":
				var tiers := {}
				for owned in g.cards_for(seat):
					tiers[Cards.CARDS[owned].tier] = true
				if tiers.size()!=value: return false
			"pair_count":
				var pairs := 0
				for face in 34:
					if g.hands[seat].count(face)==2: pairs += 1
				if pairs!=value: return false
			"seat_wind":
				if posmod(seat-g.dealer,4)!=value: return false
			"last_winner":
				if (g.previous_winner==seat)!=value: return false
			"source_dealer":
				if info.source<0 or (info.source==g.dealer)!=value: return false
			"source_offset":
				if info.source<0 or posmod(info.source-seat,4)!=value: return false
			"tile_kind":
				if not _tile_kind(info.tile,value): return false
			"meld_in":
				if info.meld_kind not in value: return false
			"draw_in":
				if not value.any(func(n): return n==g.powers[seat].active_draws): return false
			"draw_lt":
				if g.powers[seat].active_draws>=value: return false
			"own_item":
				if (info.item_card == card) != value: return false
			"wall_lt":
				if info.get("wall",g.wall.size()) >= value: return false
			"wall_gte":
				if info.get("wall",g.wall.size()) < value: return false
			"draw_gte":
				if g.powers[seat].active_draws < value: return false
			"round_gte":
				if g.number < value: return false
			"flower_gte":
				if g.flowers[seat].size() < value: return false
			"dealer":
				if (g.dealer == seat) != value: return false
			"listening":
				if g.powers[seat].get("listening",false)!=value: return false
			"hand_locked":
				if g.listening(seat)!=value: return false
			"winner":
				if (g.winner == seat) != value: return false
			"draw_game":
				if (g.winner < 0) != value: return false
			"tile_suit":
				if int(info.get("tile",-9))/9 != int(value): return false
			"tile_rank":
				if info.tile >= 27 or int(info.tile)%9+1 != int(value): return false
			"is_wildcard":
				if (info.tile == g.wildcard) != value: return false
			_:
				if info.get(key) != value: return false
	return true

# Called only after the action was accepted. Query hooks (win, availability,
# recommendations and visibility) are pure and never spend a charge or draw RNG.
static func emit(g, seat: int, event: String, info := {}) -> void:
	for card in g.cards_for(seat):
		_run(g,seat,card,event,info)

static func others(g, seat: int, event: String, info := {}) -> void:
	info.source = seat
	for other in range(4):
		if other != seat:
			emit(g,other,event,info)

static func flower(g, seat: int) -> void:
	var face: int = g.flowers[seat].back() if not g.flowers[seat].is_empty() else -1
	var info := {"source":seat,"flower":face,"flower_group":"seasons" if face<38 else "plants"}
	emit(g,seat,"on_flower",info)
	others(g,seat,"on_other_flower",info)
	for owner in 4:
		emit(g,owner,"on_table_flower",info)

static func _collect(p: Dictionary, card: int, e: Dictionary, tiles: Array) -> void:
	var total := 0
	for tile in tiles:
		if tile < 27:
			mark_target(p,card,e,tile if e.get("same_suit",false) else tile%9)
	var seen := used_targets(p,card,e)
	for suit in (3 if e.get("same_suit",false) else 1):
		for line in e.lines:
			if line.all(func(rank): return seen.has(9*suit+rank-1)):
				total += e.value
	var state := _state(p,card)
	var gained: int = mini(total,e.max)-state.counts.get(e.index,0)
	state.counts[e.index] = mini(total,e.max)
	state.round_bonus += gained
	p.bonus += gained

# Registered passives may switch on mid-hand, including after an item use.
static func active(g, seat: int, action: String) -> bool:
	for id in g.cards_for(seat):
		var e := Cards.trait_for(id,action)
		if not e.is_empty() and matches(g,seat,e.get("if",{}),{},id):
			return true
	return false

# Only for the owner's view. Test the upcoming discard threshold without
# applying an event, spending a charge or changing the current win rights.
static func claim_notice(g, seat: int, card: int) -> String:
	var block := Cards.trait_for(card,"self_draw_only")
	if block.has("if") and matches(g,seat,block["if"],{},card):
		var power: Dictionary = g.powers[seat]
		if power.dance_finished and not power.dance_can_self_draw:
			return "已停摸 · 不能应牌"
		return "仅可自摸 · 不能应牌"
	var deny := Cards.trait_for(card,"deny_win")
	if deny.is_empty(): return ""
	var condition: Dictionary = deny.get("if",{})
	if matches(g,seat,condition,{},card):
		return "不能点胡或抢杠胡"
	if condition.has("passed_draw_gte") and g.turn==seat and g.phase==g.Phase.DISCARD:
		if matches(g,seat,condition,{"passed_draw":g.powers[seat].active_draws},card):
			return "本次出牌后不能点胡或抢杠胡"
	return ""

static func dangerous(g, seat: int, face: int) -> bool:
	if g.Technique.protected_face(g,seat)==face and (g.double_draws.is_empty() or g.hands[seat].count(face)<2):
		return false
	for other in 4:
		if seat!=other and g.may_claim_win(other) and Scoring.completes(g.hands[other],g.melds[other],g.scoring_wildcard(other),face,false):
			return true
	return false

static func item_used(g, seat: int, card: int, kind: String, face: int) -> void:
	if kind not in ["added","concealed","wildcard"] and not Cards.trait_for(card,"item").get("replay",false):
		var state := _state(g.powers[seat],card)
		if not state.has("modes_used"): state.modes_used = []
		if kind not in state.modes_used: state.modes_used.append(kind)
	emit(g,seat,"on_item",{"tile":face,"item_card":card})

# The item just used never refunds itself. This changes only the stored
# cooldown, never availability conditions, resources or spent charges.
static func _reduce_wait(g, seat: int, owner: int, used: int, e: Dictionary) -> void:
	if (used==owner)!=(e.target=="others"): return
	for id in g.cards_for(seat):
		if id==used or (e.target=="self" and id!=owner) or not Cards.ITEMS.has(id): continue
		var wait: int = g.stored_wait(seat,id)
		if wait<=0: continue
		var remaining := maxi(0,wait-e.value)
		# Two unlimited, short-cooldown items in a player pack could otherwise
		# recharge one another forever without the player or bot discarding.
		var item := Cards.trait_for(id,"item")
		if remaining==0 and not item.has("limit") and not item.get("unique_target",false):
			var state := _state(g.powers[seat],id)
			if state.get("refilled",false):
				remaining = 1
			else:
				state.refilled = true
		g._set_item_wait(seat,id,remaining)

static func _run(g, seat: int, card: int, event: String, info: Dictionary) -> void:
	for e in Cards.hooks(card,event):
		if e.action=="reduce_wait":
			_reduce_wait(g,seat,card,info.item_card,e)
			continue
		if event=="on_pung" and e.action=="prepare":
			# Count eligible melds even when the player skips this offer.
			var state := _state(g.powers[seat],card)
			if not state.has("pung_offers"): state.pung_offers = []
			if matches(g,seat,e.get("if",{}),info,card):
				var count := spent(g.powers[seat],card,e)+1
				state.counts[e.index] = count
				var every: int = e.get("every",1)
				if count%every==0 and count/every<=e.get("limit",100):
					state.pung_offers.append(e.index)
			continue
		if e.action == "collect_lines":
			_collect(g.powers[seat],card,e,info.tiles)
		elif e.action == "clear_counter" and matches(g,seat,e.get("if",{}),info,card):
			_state(g.powers[seat],card).counters[e.name] = 0
		elif e.action == "clear_bonus" and matches(g,seat,e.get("if",{}),info,card):
			var state := _state(g.powers[seat],card)
			g.powers[seat].bonus -= state.match_bonus
			state.match_bonus = 0
		if e.action not in ["add_bonus","add_counter","random_wildcard"]:
			continue
		if e.get("per_tile",false):
			for tile in info.tiles:
				var copy := info.duplicate()
				copy.tile = tile
				_trigger(g,seat,card,e,copy)
		else:
			_trigger(g,seat,card,e,info)

static func _new_value(state: Dictionary, e: Dictionary, info: Dictionary) -> bool:
	var key = info.get(e.distinct)
	match e.distinct:
		"rank":
			if info.tile >= 27: return false
			key = int(info.tile)%9+1
		"suit":
			key = int(info.tile)/9
	if not state.seen.has(e.index):
		state.seen[e.index] = {}
	if state.seen[e.index].has(key):
		return false
	state.seen[e.index][key] = true
	return true

static func _trigger(g, seat: int, card: int, e: Dictionary, info: Dictionary) -> void:
	if not matches(g,seat,e.get("if",{}),info,card):
		return
	var p: Dictionary = g.powers[seat]
	var state := _state(p,card)
	if e.has("distinct") and not _new_value(state,e,info):
		return
	var count: int = state.counts.get(e.index,0)+1
	state.counts[e.index] = count
	var every: int = e.get("every",1)
	if count % every == 0 and count/every <= e.get("limit",1000000):
		match e.action:
			"add_counter":
				var value: int = _higher_scores(g,seat) if e.value is String and e.value=="higher_scores" else (int(info.tile)%9+1 if e.value is String else e.value)
				var old := counter(p,card,e.name)
				state.counters[e.name] = old+clampi(value,0,maxi(0,e.get("max",1000)-old))
			"add_bonus":
				var value: int = int(info.tile)%9+1 if e.value is String else e.value
				value = clampi(value,0,maxi(0,e.get("max",10000)-bonus_for(p,card)))
				var key := "match_bonus" if e.get("scope") == "match" else "round_bonus"
				state[key] += value
				p.bonus += value
			"random_wildcard":
				var hand: Array = g.hands[seat]
				if hand.is_empty() or g.pass_locked(seat) or (g.listening(seat) and e.on != "on_discard_claimed"):
					return
				var index: int = g.rng.randi_range(0,hand.size()-1)
				var before: int = hand[index]
				g._replace_hand_tile(seat,index,g.wildcard)
				hand.sort()
				g.augment_triggered.emit(seat,card,Cards.CARDS[card].title+" · 化为癞子",[before],[g.wildcard])

static func discard(g, tiles: Array, declared: bool) -> void:
	var info := {"tiles":tiles,"tile":tiles[0],"manual":declared or not g.listening(g.turn)}
	g.powers[g.turn].last_discard_draw = g.powers[g.turn].active_draws
	g.powers[g.turn].probes.clear()
	g.powers[g.turn].inspected.clear()
	g.powers[g.turn].active_pickup = false
	if declared:
		g.powers[g.turn].listen_draw = g.powers[g.turn].active_draws
		emit(g,g.turn,"on_listen",info)
		others(g,g.turn,"on_other_listen")
	emit(g,g.turn,"on_discard",info)
	others(g,g.turn,"on_other_discard",info)
	for card in g.cards_for(g.turn):
		g.powers[g.turn].abilities.get(card,{}).erase("refilled")
		var wait: int = g.stored_wait(g.turn,card)
		if wait > 0:
			g._set_item_wait(g.turn,card,maxi(0,wait-tiles.size()))

static func meld(g, seat: int, data: Dictionary) -> bool:
	var face: int = g.offered if data.kind == "chow" else data.tiles[0]
	var info := {"tile":face,"meld_kind":data.kind,"source":g.turn}
	var special: bool = data.kind=="chow" and g.Technique.complete_chow(g,seat,face,data.tiles[0])
	if data.kind == "chow" and not special and posmod(seat-g.turn,4) != 1:
		var card: int = g.ability(seat,"chow_from")
		if card: consume(g.powers[seat],card,Cards.trait_for(card,"chow_from"))
	if data.kind=="pung":
		for state in g.powers[seat].abilities.values():
			state.erase("pung_offers")
	emit(g,seat,"on_meld",info)
	emit(g,seat,"on_"+data.kind if data.kind in ["chow","pung"] else "on_kong",info)
	others(g,seat,"on_other_meld",{"meld_kind":data.kind})
	return special

static func finish(g) -> void:
	for seat in range(4):
		emit(g,seat,"on_round_end")
	g.hand_finished.emit()

# A bonus may change which valid division is best. Use the original fan
# breakdown for all predicates, including when a pack title matches a fan.
static func needs_divisions(g, seat: int) -> bool:
	for id in g.cards_for(seat):
		if "score_divisions" in Cards.CARDS[id].tags: return true
	return false

static func score(g, seat: int, result: Dictionary, hand: Array, win: int, self_draw: bool, wall: int) -> void:
	if g.cards_for(seat).is_empty() and not g.powers[seat].has("technique"): return
	var jokers := hand.count(g.wildcard)
	for group in g.melds[seat]:
		jokers += group.tiles.count(g.wildcard)
	var info := {"wall":wall,"self_draw":self_draw,"tile":win,"kong_draw":self_draw and g.kong_draw,
		"rob_kong":not self_draw and g.rob_kong,"source":-1 if self_draw else g.turn,"wildcards":jokers}
	var has_picks: bool = not g.powers[seat].get("picks",{}).is_empty()
	info.flush = _flush(g,seat,hand,result) if has_picks else -1
	_score_one(g,seat,result,hand,info)
	var options: Array = result.get("options",[])
	# For these same physical tiles all predicates are constant except the
	# scored MCR breakdown and the suit after substitutions. Cache just the
	# scoring fields within this win. Groups, win_as and included stay distinct.
	var cache := {}
	for option in options:
		info.flush = _flush(g,seat,hand,option) if has_picks else -1
		var key := [option.details,info.flush]
		if cache.has(key):
			var previous: Dictionary = cache[key]
			option.fan = previous.fan
			option.details = previous.details.duplicate()
			option.patterns = previous.patterns.duplicate()
		else:
			_score_one(g,seat,option,hand,info)
			# info.fans is the untouched, pre-bonus dictionary.
			cache[[info.fans,info.flush]] = option
	if options.size()>0 and needs_divisions(g,seat):
		# Preserve the native order within each tied group.
		var buckets := {}
		for option in options:
			if not buckets.has(option.fan): buckets[option.fan] = []
			buckets[option.fan].append(option)
		var values := buckets.keys()
		values.sort()
		options.clear()
		for i in range(values.size()-1,-1,-1):
			options.append_array(buckets[values[i]])
		if options[0].fan>result.fan:
			result.merge(options[0].duplicate(true),true)

static func _score_one(g, seat: int, result: Dictionary, hand: Array, info: Dictionary) -> void:
	info.fans = result.details.duplicate()
	var multipliers := []
	for card in g.cards_for(seat):
		var amount := bonus_for(g.powers[seat],card)
		var title: String = Cards.CARDS[card].title
		for e in Cards.hooks(card,"on_win"):
			if not matches(g,seat,e.get("if",{}),info,card):
				continue
			match e.action:
				"multiply_fan":
					multipliers.append([title,e.value])
				"add_fan":
					amount += e.value
				"counter_fan":
					amount += counter(g.powers[seat],card,e.name)*e.value
				"suit_fan":
					for face: int in hand:
						if face/9 == e.suit: amount += e.value
					for group in g.melds[seat]:
						for face: int in group.tiles:
							if face/9 == e.suit: amount += e.value
		if amount > 0:
			_apply(result,title,amount,1)
	var reward: int = g.Technique.bonus(g,seat,info.tile)
	if reward>0:
		var skill: Dictionary = g.technique_for(seat)
		_apply(result,skill.get("bonus_name",skill.name),reward,1)
	for multiplier in multipliers:
		_apply(result,"%s ×%d" % multiplier,0,multiplier[1])

# Replace only the concealed joker copies. Exposed melds use printed faces.
static func _flush(g, seat: int, hand: Array, result: Dictionary) -> int:
	var faces := hand.duplicate()
	for substitute in result.get("substitutions",[]):
		faces.erase(g.wildcard)
	faces.append_array(Array(result.get("substitutions",[])))
	for meld in g.melds[seat]:
		faces.append_array(meld.tiles)
	var suit := -1
	for tile: int in faces:
		if tile<27:
			if suit!=-1 and tile/9!=suit: return -1
			suit = tile/9
	return suit

static func _apply(result: Dictionary, source: String, bonus: int, factor: int) -> void:
	var value: int = bonus+result.fan*(factor-1)
	result.fan += value
	result.details[source] = result.details.get(source,0)+value
	result.patterns.append("%s +%d" % [source,value])
