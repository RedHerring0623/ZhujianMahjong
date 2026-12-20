extends RefCounted

const Cards = preload("res://game/augments.gd")
const Draw = preload("res://game/augments/draw.gd")
const Effects = preload("res://game/augments/effects.gd")
const Item = preload("res://game/augments/item.gd")
const Edits = preload("res://game/augments/edits.gd")

static func may_chow(g, seat: int) -> bool:
	var distance := posmod(seat-g.turn,4)
	if distance == 1:
		return true
	var card: int = g.ability(seat,"chow_from")
	if not card:
		return false
	var effect := Cards.trait_for(card,"chow_from")
	if effect.has("limit") and Effects.spent(g.powers[seat],card,effect) >= effect.limit:
		return false
	if effect.from=="dealer":
		return distance==2 if seat==g.dealer else g.turn==g.dealer
	return distance==2 or (distance==3 and effect.from=="any")

static func after_pung(g) -> void:
	for card in g.cards_for(g.turn):
		if not Edits.preparations(g,g.turn,card).is_empty():
			g.opening_queue.append([g.turn,card,"pung"])
	next_opening(g)

static func next_opening(g) -> void:
	while not g.opening_queue.is_empty() and g.opening_queue[0].size()==3:
		var entry: Array = g.opening_queue.pop_front()
		if entry[2]=="pledge":
			g.effect_seat = entry[0]
			g.effect_card = entry[1]
			g.phase = g.Phase.PLEDGE
			return
		if not Edits.preparations(g,entry[0],entry[1]).is_empty():
			g.effect_seat = entry[0]
			g.effect_card = entry[1]
			g.phase = g.Phase.PREPARE
			if entry[2]=="pung":
				var data := Edits.context(g,entry[0],entry[1],true)
				if not range(data.modes.size()).any(func(i): return not Edits.eligible(data,i).is_empty()):
					continue
			return
	if g.meld_discard:
		g.phase = g.Phase.CONVERT if g.has_ability(g.turn,"choose_wildcard") and not g.powers[g.turn].converted_after_pung else g.Phase.DISCARD
		return
	if g.opening_queue.is_empty():
		g._opening_pickup()
		return
	var next: Array = g.opening_queue.pop_front()
	g.effect_seat = next[0]
	g.effect_card = next[1]
	var power: Dictionary = g.powers[g.effect_seat]
	var exchange = Cards.trait_for(g.effect_card,"exchange")
	if not exchange.is_empty():
		for i in range(exchange.numbers+exchange.honors):
			power.exchange_pool.append(g.rng.randi_range(0, 26) if i < exchange.numbers else g.rng.randi_range(27, 33))
		g.phase = g.Phase.EXCHANGE
		g.augment_triggered.emit(g.effect_seat, g.effect_card, Cards.CARDS[g.effect_card].title+" · 换牌区", [], power.exchange_pool.duplicate())
	else:
		g.phase = g.Phase.REFORGE

# Source and copy target are indices in the same sorted hand snapshot.
static func use_item(g, source: int, target := -1, card := -1) -> bool:
	if card == -1:
		card = g.powers[g.turn].augment
	if g.listening(g.turn) or not g.has_card(g.turn,card):
		return false
	var hand: Array = g.hands[g.turn]
	if g.phase != g.Phase.DISCARD or source < 0 or source >= hand.size() or g.item_wait(g.turn,card) != 0:
		return false
	var before: int = hand[source]
	var after: int
	var item := Cards.trait_for(card,"item")
	match Cards.item_kind(card):
		"wildcard":
			if before == g.wildcard:
				return false
			after = g.wildcard
		"suit":
			if target < 0 or target > 3:
				return false
			var choices := []
			for face in range(target * 9, mini(34, target * 9 + 9)):
				if face != g.wildcard and face != before:
					choices.append(face)
			after = choices[g.rng.randi_range(0, choices.size()-1)]
		"copy":
			if target < 0 or target >= hand.size() or target == source or before == g.wildcard or hand[target] == g.wildcard:
				return false
			after = hand[target]
		"shift","resuit","echo":
			after = Item.transform(item.kind,before,target,g.wildcard,Item.last(g.rivers[g.turn]))
			if after < 0:
				return false
		_:
			return false
	Effects.consume(g.powers[g.turn],card,item)
	g._set_item_wait(g.turn,card,item.cooldown)
	g._replace_hand_tile(g.turn,source,after)
	hand.sort()
	Effects.item_used(g,g.turn,card,item.kind,after)
	g.augment_triggered.emit(g.turn, card, item.name, [before], [after])
	return true

static func convert_to_wildcard(g, face: int, bench_slot := -1) -> bool:
	if g.phase != g.Phase.CONVERT or face < 0 or face >= 34:
		return false
	var slots: Array = g.powers[g.turn].bench
	if bench_slot < -1 or bench_slot >= slots.size() or (bench_slot >= 0 and slots[bench_slot] != face):
		return false
	# Equal copies are assigned to occupied slots in slot order, then to the visible hand.
	var copy := slots.count(face) if bench_slot == -1 else slots.slice(0,bench_slot).count(face)
	var index := -1
	for i in range(copy+1):
		index = g.hands[g.turn].find(face,index+1)
		if index < 0:
			return false
	g._replace_hand_tile(g.turn,index,g.wildcard)
	g.hands[g.turn].sort()
	g.powers[g.turn].converted_after_pung = true
	g.phase = g.Phase.DISCARD
	var card = g.ability(g.turn,"choose_wildcard")
	g.augment_triggered.emit(g.turn,card,Cards.CARDS[card].title+" · 化为癞子", [face], [g.wildcard])
	return true

static func begin_carry(g) -> bool:
	if not g.has_ability(0,"carry") or g.phase != g.Phase.FINISHED or g.number == 0:
		return false
	g.carry_pool = g.hands[0].duplicate()
	for meld in g.melds[0]:
		g.carry_pool.append_array(meld.tiles)
	g.phase = g.Phase.CARRY
	return true

static func confirm_carry(g, selected: Array) -> bool:
	if g.phase != g.Phase.CARRY or (not selected.is_empty() and selected.size() != 5):
		return false
	if not g._contains_tiles(g.carry_pool, selected):
		return false
	g._deal(selected.duplicate())
	return true

static func _different_tile(g, old: int) -> int:
	var face = g.rng.randi_range(0, 32)
	return face + 1 if face >= old else face

static func reforge(g, selected: Array) -> bool:
	if g.phase != g.Phase.REFORGE or selected.size() > g.reforge_limit() or not g._contains_tiles(g.hands[g.effect_seat], selected):
		return false
	var replacements := []
	var indices := []
	var remaining = g.hands[g.effect_seat].duplicate() as Array
	for face in selected:
		var index = remaining.find(face)
		remaining[index] = -1
		indices.append(index)
		var after := _different_tile(g,face)
		g._replace_hand_tile(g.effect_seat,index,after)
		replacements.append(after)
	if not selected.is_empty():
		g.augment_triggered.emit(g.effect_seat, g.effect_card, "%s · %d 张" % [Cards.CARDS[g.effect_card].title,selected.size()], selected.duplicate(), replacements)
	var changes = Draw.replace_hand_suits(g,g.effect_seat, indices)
	g.hands[g.effect_seat].sort()
	for change in changes:
		g.augment_triggered.emit(g.effect_seat,change[0],Cards.CARDS[change[0]].title,change[1],change[2])
	g._next_opening_effect()
	return true

# Last Dance takes its draw first. Both exchange effects then swap one for one.
static func exchange_pick(g, pool_index: int, hand_index := -1) -> bool:
	if g.phase != g.Phase.EXCHANGE or pool_index < 0 or pool_index >= g.powers[g.effect_seat].exchange_pool.size():
		return false
	var tile: int = g.powers[g.effect_seat].exchange_pool[pool_index]
	if needs_exchange_draw(g) and hand_index == -1:
		g.powers[g.effect_seat].exchange_pool.remove_at(pool_index)
		g.hands[g.effect_seat].append(tile)
		g.drawn = tile
	elif not needs_exchange_draw(g) and hand_index >= 0 and hand_index < g.hands[g.effect_seat].size():
		var outgoing: int = g.hands[g.effect_seat][hand_index]
		g._replace_hand_tile(g.effect_seat,hand_index,tile)
		g.powers[g.effect_seat].exchange_pool[pool_index] = outgoing
		if Cards.has(g.effect_card,"final_exchange"):
			g.drawn = tile
	else:
		return false
	g.hands[g.effect_seat].sort()
	g.powers[g.effect_seat].exchange_pool.sort_custom(func(a: int, b: int):
		return (-1 if a == g.wildcard else a) < (-1 if b == g.wildcard else b))
	return true

static func needs_exchange_draw(g) -> bool:
	return Cards.has(g.effect_card,"final_exchange") and g.drawn < 0

static func finish_exchange(g) -> bool:
	if g.phase != g.Phase.EXCHANGE or needs_exchange_draw(g):
		return false
	if Cards.has(g.effect_card,"exchange"):
		g.powers[g.effect_seat].exchange_pool.clear()
		g._next_opening_effect()
		return true
	# Insert unused tiles back at random positions; keep the rest of the wall in order.
	for face in g.powers[g.effect_seat].exchange_pool:
		g.wall.insert(g.rng.randi_range(0, g.wall.size()), face)
	g.powers[g.effect_seat].exchange_pool.clear()
	g.hands[g.effect_seat].sort()
	g.phase = g.Phase.DISCARD
	g.powers[g.effect_seat].dance_finished = true
	g.Technique.refresh(g,g.effect_seat)
	g.powers[g.effect_seat].dance_can_self_draw = true
	g.augment_triggered.emit(g.effect_seat, g.effect_card, "舞毕 · 可自摸或出牌", [], [g.drawn])
	return true

static func set_bench(g, slot: int, face: int, seat := 0) -> bool:
	if not g.has_ability(seat,"bench") or slot < 0 or slot >= g.powers[seat].bench.size():
		return false
	if face == -1:
		g.powers[seat].bench[slot] = -1
		return true
	if g.listening(seat) or g.phase not in [g.Phase.DISCARD, g.Phase.CLAIM]:
		return false
	if face < 0 or face > 33 or g.hands[seat].count(face) <= g.powers[seat].bench.count(face):
		return false
	g.powers[seat].bench[slot] = face
	return true

static func roll_bench(g, seat := 0) -> void:
	var before := []
	var after := []
	for i in range(g.powers[seat].bench.size()):
		var old: int = g.powers[seat].bench[i]
		if old >= 0:
			var face := _different_tile(g,old)
			g.hands[seat].erase(old)
			var locks: Array = g.powers[seat].locked_tiles
			if locks.count(old) > g.hands[seat].count(old):
				locks[locks.find(old)] = face
			g.powers[seat].bench[i] = face
			before.append(old)
			after.append(face)
	g.hands[seat].append_array(after)
	g.hands[seat].sort()
	g.Technique.refresh(g,seat)
	if not after.is_empty():
		var card = g.ability(seat,"bench")
		g.augment_triggered.emit(seat,card,Cards.CARDS[card].title+" · 轮转", before, after)
