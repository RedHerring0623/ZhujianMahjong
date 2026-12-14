extends RefCounted

signal opening_dealt(player_tiles: Array)
signal hand_finished
signal tiles_drawn(seat: int, tiles: Array)
signal guided_draw_selected(seat: int, pool: int, available: int, held_pace: bool)
signal meld_formed(seat: int, meld: Dictionary)
signal tiles_discarded(seat: int, tiles: Array)
signal augment_triggered(seat: int, id: int, caption: String, old_tiles: Array, new_tiles: Array)

const Tiles = preload("res://game/tiles.gd")
const Scoring = preload("res://game/scoring.gd")
const Augments = preload("res://game/augments.gd")
const Oracle = preload("res://game/oracle.gd")
enum Phase { DISCARD, CLAIM, FINISHED, REFORGE, EXCHANGE, CARRY, CONVERT, STARGAZE }
const BOT_MIN_FAN := 8
const PRIORITY := {"pass": 0, "chow": 1, "pung": 2, "kong": 2, "win": 3}

var rng := RandomNumberGenerator.new()
var guided_weights := [34, 33, 32, 1]
var guided_hold_percent := 95
var last_guided_pool := -1
var _listen_key := []
var _listen_choices := []
var _oracle_state := {}
var _oracle_faces := []
var hands := [[], [], [], []]
var melds := [[], [], [], []]
var rivers := [[], [], [], []]
var flowers := [[], [], [], []]
var kong_draw := false
var opening_draw := false
var wall: Array = []
var scores := [0, 0, 0, 0]
var opening_scores := [0, 0, 0, 0]
var dealer := 0
var number := 0
var turn := 0
var phase := Phase.FINISHED
var drawn := -1
var offered := -1
var double_draws: Array = []
var supplement_for_pair := false
var offered_pair: Array = []
var rob_kong := false
var winner := -1
var winning_river_index := -1
var winning_tile := -1
var result := ""
var wildcard := -1
var winning_score := {}
var payment := ""
var last_play := ""
var last_river_seat := -1
# Each seat owns its card and its temporary effects. The solo UI reads seat zero.
var powers := [{}, {}, {}, {}]
var opening_queue: Array = []
var effect_seat := 0
var effect_card := Augments.Id.NONE
var augment_pools := [[], [], [], []]
var meld_discard := false
var carry_pool: Array = []
var multiplayer_names: Array = []

func _init() -> void:
	for seat in range(4):
		powers[seat] = _power(Augments.Id.NONE)

func _power(card: int) -> Dictionary:
	return {"augment":card, "active_draws":0, "dance_finished":false, "dance_can_self_draw":false,
		"exchange_pool":[], "bench":[-1,-1], "locked_tiles":[], "converted_after_pung":false, "bonus":0, "item_wait":0, "item_waits":{}}

func cards_for(seat: int) -> Array:
	if not augment_pools[seat].is_empty():
		return augment_pools[seat]
	var card: int = powers[seat].augment
	return [] if card == Augments.Id.NONE else [card]

func has_card(seat: int, card: int) -> bool:
	return powers[seat].augment == card or augment_pools[seat].has(card)

func item_wait(seat: int, card: int) -> int:
	if powers[seat].augment == card:
		return powers[seat].get("item_wait",0)
	return powers[seat].get("item_waits",{}).get(card,0)

func _set_item_wait(seat: int, card: int, wait: int) -> void:
	if powers[seat].augment == card:
		powers[seat].item_wait = wait
	else:
		powers[seat].item_waits[card] = wait

var augment: int:
	get: return powers[0].augment
	set(value): powers[0].augment = value
var active_draws: int:
	get: return powers[0].active_draws
	set(value): powers[0].active_draws = value
var dance_finished: bool:
	get: return powers[0].dance_finished
	set(value): powers[0].dance_finished = value
var dance_can_self_draw: bool:
	get: return powers[0].dance_can_self_draw
	set(value): powers[0].dance_can_self_draw = value
var exchange_pool: Array:
	get: return powers[0].exchange_pool
	set(value): powers[0].exchange_pool = value
var bench: Array:
	get: return powers[0].bench
	set(value): powers[0].bench = value
var locked_tiles: Array:
	get: return powers[0].locked_tiles
	set(value): powers[0].locked_tiles = value
var converted_after_pung: bool:
	get: return powers[0].converted_after_pung
	set(value): powers[0].converted_after_pung = value

func seat_name(seat: int) -> String:
	if multiplayer_names.size() == 4:
		return str(multiplayer_names[seat])
	return Tiles.WINDS[posmod(seat - dealer, 4)] + ("家（你）" if seat == 0 else "家")

func start_hand() -> void:
	_deal([])

func _deal(carried: Array) -> void:
	_deal_four([carried, [], [], []])

func _deal_four(carried: Array) -> void:
	opening_queue.clear()
	double_draws.clear()
	offered_pair.clear()
	supplement_for_pair = false
	meld_discard = false
	carry_pool.clear()
	for seat in range(4):
		powers[seat] = _power(powers[seat].augment)
	drawn = -1
	kong_draw = false
	opening_draw = false
	dealer = number % 4
	number += 1
	winner = -1
	winning_river_index = -1
	winning_tile = -1
	opening_scores = scores.duplicate()
	result = ""
	winning_score = {}
	payment = ""
	wildcard = rng.randi_range(0, 33)
	offered = -1
	last_river_seat = -1
	rob_kong = false
	hands = [[], [], [], []]
	melds = [[], [], [], []]
	rivers = [[], [], [], []]
	flowers = [[], [], [], []]
	wall.clear()
	for tile in range(34):
		for copy in range(4):
			wall.append(tile)
	for flower in range(34, 42):
		wall.append(flower)
	for i in range(wall.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: int = wall[i]
		wall[i] = wall[j]
		wall[j] = tmp
	var opening_events := [[],[],[],[]]
	var gifts := carried.duplicate(true)
	for seat in range(4):
		for card in cards_for(seat):
			var generated := Augments.opening_tiles(card, rng, wildcard)
			if card == Augments.Id.PATH:
				generated = carried[seat]
			else:
				gifts[seat].append_array(generated)
			if Augments.SUITS.has(card):
				powers[seat].locked_tiles.append_array(generated)
			if not generated.is_empty():
				opening_events[seat].append([card,[],generated])
			if card in [Augments.Id.REFORGE, Augments.Id.GRAB_BAG]:
				opening_queue.append([seat,card])
	for i in range(13):
		for seat in range(4):
			if i < gifts[seat].size():
				hands[seat].append(gifts[seat][i])
			else:
				hands[seat].append(wall.pop_back())
	for offset in range(4):
		var seat := (dealer + offset) % 4
		for tile: int in hands[seat].duplicate():
			if tile >= 34:
				flowers[seat].append(tile)
				hands[seat].erase(tile)
				hands[seat].append(_take_tile(seat, true))
		opening_events[seat].append_array(_replace_hand_suits(seat, range(hands[seat].size())))
	turn = dealer
	last_play = seat_name(dealer) + "坐庄"
	opening_dealt.emit(hands[0].duplicate())
	for hand in hands:
		hand.sort()
	for seat in range(4):
		for event in opening_events[seat]:
			augment_triggered.emit(seat,event[0],Augments.CARDS[event[0]].title+" · 起手",event[1],event[2])
	_next_opening_effect()

func _next_opening_effect() -> void:
	if opening_queue.is_empty():
		_opening_pickup()
		return
	var next: Array = opening_queue.pop_front()
	effect_seat = next[0]
	effect_card = next[1]
	var power: Dictionary = powers[effect_seat]
	if effect_card == Augments.Id.GRAB_BAG:
		for i in range(5):
			power.exchange_pool.append(rng.randi_range(0, 26) if i < 3 else rng.randi_range(27, 33))
		phase = Phase.EXCHANGE
		augment_triggered.emit(effect_seat, effect_card, "大百宝袋 · 换牌区", [], power.exchange_pool.duplicate())
	else:
		phase = Phase.REFORGE

func _opening_pickup() -> void:
	_draw(dealer)
	opening_draw = true

func _take_tile(seat: int, from_tail: bool, growth := false, guided := false) -> int:
	while not wall.is_empty():
		var index := 0 if from_tail else wall.size()-1
		if growth and wall[index] < 34:
			return _take_growth(seat,index,guided)
		if guided and wall[index] < 34:
			_select_guided(seat,index)
		var tile: int = wall.pop_front() if from_tail else wall.pop_back()
		if tile < 34:
			return tile
		flowers[seat].append(tile)
		from_tail = true
		kong_draw = false
	return -1

func _take_growth(seat: int, index: int, guided := false) -> int:
	var counts := [0, 0, 0, 0]
	for tile: int in hands[seat]:
		counts[tile / 9] += 1
	var most: int = counts.max()
	var candidates := []
	for i in range(wall.size()):
		var face: int = wall[i]
		if face < 34 and counts[face / 9] == most:
			candidates.append(i)
	if not candidates.is_empty():
		if guided and _select_guided(seat,index,candidates):
			return wall.pop_at(index)
		var source: int = candidates[rng.randi_range(0, candidates.size()-1)]
		var face: int = wall[source]
		wall[source] = wall[index]
		wall.remove_at(index)
		return face
	# Depleted suits still grant the promised draw as an external tile.
	var faces := []
	for face in range(34):
		if counts[face / 9] == most:
			faces.append(face)
	return faces[rng.randi_range(0, faces.size()-1)]

func _replace_hand_suits(seat: int, indices: Array) -> Array:
	var changes := {}
	for i in indices:
		var before: int = hands[seat][i]
		var card := _replacement_card(seat,before)
		if card == Augments.Id.NONE:
			continue
		var after := _replace_suit(seat,before)
		_replace_hand_tile(seat,i,after)
		if not changes.has(card):
			changes[card] = [card,[],[]]
		changes[card][1].append(before)
		changes[card][2].append(after)
	return changes.values()

func _replacement_card(seat: int, face: int) -> int:
	for card in cards_for(seat):
		if Augments.REPLACED_SUITS.get(card,-1) == face / 9:
			return card
	return Augments.Id.NONE

func _replace_suit(seat: int, face: int) -> int:
	if _replacement_card(seat,face) == Augments.Id.NONE:
		return face
	var options := []
	for candidate in range(34):
		if _replacement_card(seat,candidate) == Augments.Id.NONE and candidate != wildcard:
			options.append(candidate)
	return options[rng.randi_range(0, options.size()-1)]

func _select_guided(seat: int, index: int, candidates_in_wall := []) -> bool:
	var stock := PackedInt32Array()
	stock.resize(34)
	for face: int in wall:
		if face < 34:
			stock[face] += 1
	var fixed := PackedInt32Array()
	fixed.resize(34)
	var has_chow := false
	for meld in melds[seat]:
		has_chow = has_chow or meld.kind == "chow"
		for face: int in meld.tiles:
			fixed[face] += 1
	var classes := McrCalculator.guided_pools(Tiles.counts(hands[seat]), stock, fixed, wildcard, melds[seat].size(), has_chow)
	var pools := [[], [], [], [], [], []]
	var shaping := [[], [], [], [], [], []]
	var has_shaping := false
	for face in range(classes.size()):
		if stock[face] and (classes[face] & 7) == 3:
			if _score_hand(seat, hands[seat]+[face], face, -1, false, wall.size()-1).is_empty():
				classes[face] = 6
	for i in (range(wall.size()) if candidates_in_wall.is_empty() else candidates_in_wall):
		var face: int = wall[i]
		if face < classes.size():
			var pool := classes[face] & 7
			if pool < pools.size():
				pools[pool].append(i)
			if pool < 3 and (classes[face] & 8) == 0:
				shaping[pool].append(i)
				has_shaping = true
	last_guided_pool = 6
	# Derive an independent roll from checkpointed state. Sampling the ability
	# should not consume the random numbers used by the discard bot.
	var draw_rng := RandomNumberGenerator.new()
	draw_rng.seed = rng.state ^ (powers[seat].active_draws << 8) ^ seat
	var available := 0
	for i in range(4):
		if not pools[i].is_empty():
			available |= 1 << i
	var held_pace := guided_hold_percent > 0 and has_shaping and draw_rng.randi_range(1,100) <= guided_hold_percent
	if held_pace:
		pools = shaping
	var total := 0
	for i in range(4):
		if not pools[i].is_empty():
			total += int(guided_weights[i])
	if total:
		var roll := draw_rng.randi_range(1, total)
		for i in range(4):
			if not pools[i].is_empty():
				roll -= int(guided_weights[i])
				if roll <= 0:
					last_guided_pool = i
					break
	elif not pools[4].is_empty():
		last_guided_pool = 4
	elif not pools[5].is_empty():
		last_guided_pool = 5
	if last_guided_pool < 6:
		var candidates: Array = pools[last_guided_pool]
		var source: int = candidates[draw_rng.randi_range(0, candidates.size()-1)]
		var original: int = wall[index]
		wall[index] = wall[source]
		wall[source] = original
	guided_draw_selected.emit(seat, last_guided_pool, available, held_pace)
	return last_guided_pool < 6

func _draw(seat: int, supplement := false) -> void:
	if not supplement:
		for i in range(4):
			if not powers[seat].dance_finished:
				break
			seat = (seat + 1) % 4
		if powers[seat].dance_finished:
			phase = Phase.FINISHED
			result = "四家舞毕 · 流局"
			hand_finished.emit()
			return
	turn = seat
	offered_pair.clear()
	if not supplement:
		double_draws.clear()
	supplement_for_pair = supplement and not double_draws.is_empty()
	offered = -1
	rob_kong = false
	opening_draw = false
	kong_draw = supplement
	if not supplement:
		powers[seat].active_draws += 1
		if has_card(seat, Augments.Id.PANDORA):
			_roll_bench(seat)
		if has_card(seat, Augments.Id.LAST_DANCE) and powers[seat].active_draws == 8:
			for i in range(20):
				var face := _take_tile(seat, false)
				if face < 0:
					break
				powers[seat].exchange_pool.append(face)
			if not powers[seat].exchange_pool.is_empty():
				drawn = -1
				effect_seat = seat
				effect_card = Augments.Id.LAST_DANCE
				phase = Phase.EXCHANGE
				augment_triggered.emit(seat, Augments.Id.LAST_DANCE, "最后一舞 · 展开 %d 张" % powers[seat].exchange_pool.size(), [], powers[seat].exchange_pool.duplicate())
				if listening(seat):
					exchange_pick(0)
					finish_exchange()
				return
		if not listening(seat) and has_card(seat, Augments.Id.STARGAZE) and wall.size() > 1:
			drawn = -1
			phase = Phase.STARGAZE
			return
	_perform_draw(seat, supplement)

func wall_preview() -> Array:
	if phase != Phase.STARGAZE:
		return []
	var top := wall.slice(maxi(0, wall.size() - 5))
	top.reverse()
	return top

# Positions, rather than faces, distinguish equal tiles and keep the rest of the wall private.
func confirm_stargaze(order: Array) -> bool:
	var top := wall_preview()
	if top.is_empty() or order.size() != top.size() or not _contains_tiles(range(top.size()), order):
		return false
	for i in range(order.size()):
		wall[wall.size() - 1 - i] = top[order[i]]
	_perform_draw(turn, false)
	return true

func _perform_draw(seat: int, supplement: bool) -> void:
	var growth := not supplement and has_card(seat,Augments.Id.GROWTH) and int(powers[seat].active_draws) <= 4
	var guided := not supplement and has_card(seat,Augments.Id.GUIDED_DRAW)
	var pickup := []
	var replacements := []
	var count := 2 if not supplement and has_card(seat,Augments.Id.HEROIC) else 1
	for i in range(count):
		var original := _take_tile(seat,supplement,growth,guided)
		if original < 0:
			break
		drawn = _replace_suit(seat,original)
		pickup.append(drawn)
		if original != drawn:
			replacements.append([_replacement_card(seat,original),original,drawn])
	if pickup.is_empty():
		drawn = -1
		phase = Phase.FINISHED
		result = "牌墙摸尽 · 流局"
		hand_finished.emit()
		return
	if pickup.size() == 2:
		double_draws = pickup.duplicate()
	hands[seat].append_array(pickup)
	hands[seat].sort()
	phase = Phase.DISCARD
	tiles_drawn.emit(seat, pickup)
	for change in replacements:
		augment_triggered.emit(seat,change[0],Augments.CARDS[change[0]].title,[change[1]],[change[2]])
	if growth:
		augment_triggered.emit(seat,Augments.Id.GROWTH,"爆炸式增长 · 摸牌",[],pickup)
	if guided and last_guided_pool < 6:
		augment_triggered.emit(seat,Augments.Id.GUIDED_DRAW,"幸运手套 · 摸牌",[],pickup)

func can_self_win(minimum_fan := 1) -> bool:
	return phase == Phase.DISCARD and drawn >= 0 and not (powers[turn].dance_finished and not powers[turn].dance_can_self_draw) and int(_score(turn).get("fan",0)) >= minimum_fan

func _score(seat: int, extra := -1, list_options := false) -> Dictionary:
	if extra >= 0 and has_card(seat, Augments.Id.SOLO):
		return {}
	if extra >= 0 or double_draws.is_empty():
		var hand: Array = hands[seat] if extra < 0 else hands[seat] + [extra]
		return _score_hand(seat, hand, drawn if extra < 0 else extra, extra, list_options)
	var remaining: Array = hands[seat].duplicate()
	if supplement_for_pair:
		remaining.erase(drawn)
	var spares: Array = []
	for face in double_draws:
		if remaining.has(face) and not spares.has(face):
			spares.append(face)
	# If a kong used both original draws, any one surplus tile can be set aside.
	if spares.is_empty() and supplement_for_pair:
		for face in remaining:
			if not spares.has(face):
				spares.append(face)
	var best := {}
	var options := []
	for spare in spares:
		var win: int = drawn if supplement_for_pair else double_draws[1 - double_draws.find(spare)]
		var hand: Array = hands[seat].duplicate()
		hand.erase(spare)
		var score := _score_hand(seat, hand, win, -1, list_options)
		if score.is_empty():
			continue
		score.winning_face = win
		score.spare = spare
		if best.is_empty() or score.fan > best.fan:
			best = score
		for division in score.get("options", []):
			division.winning_face = win
			division.spare = spare
			options.append(division)
	if list_options and not best.is_empty():
		options.sort_custom(func(a,b): return a.fan > b.fan)
		best.options = options
	return best

func _score_hand(seat: int, hand: Array, win: int, extra: int, list_options: bool, wall_after := -1) -> Dictionary:
	var flags := Scoring.SELF_DRAW if extra < 0 else 0
	if wall_after == 0 or (wall_after < 0 and wall.is_empty()):
		flags |= Scoring.LAST_WALL
	if (extra < 0 and kong_draw) or (extra >= 0 and rob_kong):
		flags |= Scoring.KONG
	if extra < 0 and (opening_draw or (wall_after >= 0 and seat == dealer and powers[seat].active_draws == 1 and last_river_seat == -1)):
		flags |= Scoring.INITIAL
	if not rob_kong:
		var visible := 0
		for other in range(4):
			visible += rivers[other].count(win)
			for meld in melds[other]:
				if meld.kind != "concealed":
					visible += meld.tiles.count(win)
		if extra >= 0:
			visible -= 1 # The offered discard is already in its river.
		if visible == 3:
			flags |= Scoring.LAST_COPY
	var score := Scoring.evaluate(hand, melds[seat], wildcard, win, flags, posmod(seat-dealer,4), round_wind(), flowers[seat].size(), list_options)
	if not score.is_empty():
		for card in cards_for(seat):
			if card != Augments.Id.ASCENSION:
				var earned: int = powers[seat].bonus if card in [Augments.Id.GLUTTON,Augments.Id.SOLO] else 0
				Augments.apply_win_bonus(card,score,wall.size(),hand,melds[seat],earned)
		if has_card(seat,Augments.Id.ASCENSION):
			Augments.apply_win_bonus(Augments.Id.ASCENSION,score,wall.size(),hand,melds[seat])
	return score

func wildcard_win_options(seat: int, claim_face := -1) -> Array:
	var extra := -1
	if phase == Phase.CLAIM and seat != turn:
		extra = offered if claim_face < 0 else claim_face
	elif phase != Phase.DISCARD or seat != turn or drawn < 0:
		return []
	if (extra >= 0 or double_draws.is_empty()) and (wildcard < 0 or (not hands[seat].has(wildcard) and extra != wildcard)):
		return []
	return _score(seat, extra, true).get("options", [])

func _settlement_score(seat: int, extra: int, option: int) -> Dictionary:
	if option == -1:
		return _score(seat, extra)
	var options := wildcard_win_options(seat, extra)
	return options[option] if option >= 0 and option < options.size() else {}

func round_wind() -> int:
	return maxi(number-1, 0) / 4 % 4

func self_win(option := -1) -> bool:
	if phase != Phase.DISCARD or drawn < 0 or (powers[turn].dance_finished and not powers[turn].dance_can_self_draw):
		return false
	var score := _settlement_score(turn, -1, option)
	if score.is_empty():
		return false
	if score.has("spare"):
		hands[turn].erase(score.spare)
		drawn = score.winning_face
	_finish_win(turn, -1, score)
	return true

func listening(seat: int) -> bool:
	return powers[seat].get("listening",false)

func listen_discards(seat: int) -> Array:
	if phase != Phase.DISCARD or seat != turn or listening(seat):
		return []
	var hand: Array = hands[seat]
	var paired := not double_draws.is_empty()
	var locks: Array = [] if meld_discard else powers[seat].locked_tiles
	var key := [hand, melds[seat], wildcard, paired, locks]
	if key == _listen_key:
		return _listen_choices
	_listen_key = key.duplicate(true)
	_listen_choices = []
	var playable := hand.duplicate()
	for face in locks:
		playable.erase(face)
	playable.sort()
	for i in range(playable.size()):
		if i > 0 and playable[i] == playable[i-1]:
			continue
		var remaining := hand.duplicate()
		remaining.erase(playable[i])
		if not paired:
			if Scoring.is_waiting(remaining,melds[seat],wildcard):
				_listen_choices.append([playable[i]])
			continue
		for j in range(i+1,playable.size()):
			if j > i+1 and playable[j] == playable[j-1]:
				continue
			var after := remaining.duplicate()
			after.erase(playable[j])
			if Scoring.is_waiting(after,melds[seat],wildcard):
				_listen_choices.append([playable[i],playable[j]])
	return _listen_choices

func declare_listen(seat: int, tiles: Array) -> bool:
	if seat != turn or not listen_discards(seat).has(tiles):
		return false
	return _discard(tiles[0],-1,false,true) if tiles.size() == 1 else _discard_pair(tiles,true)

func discard_pickup() -> bool:
	if phase != Phase.DISCARD or not listening(turn) or drawn < 0:
		return false
	return discard(drawn) if double_draws.is_empty() else discard_pair(double_draws.duplicate())

# Source and copy target are indices in the same sorted hand snapshot.
func use_item(source: int, target := -1, card := -1) -> bool:
	if card == -1:
		card = powers[turn].augment
	if listening(turn) or not has_card(turn,card):
		return false
	var hand: Array = hands[turn]
	if phase != Phase.DISCARD or source < 0 or source >= hand.size() or item_wait(turn,card) != 0:
		return false
	var before: int = hand[source]
	var after: int
	match card:
		Augments.Id.FORGE:
			if before == wildcard:
				return false
			after = wildcard
			_set_item_wait(turn,card,8)
		Augments.Id.CHEF:
			if target < 0 or target > 3:
				return false
			var choices := []
			for face in range(target * 9, mini(34, target * 9 + 9)):
				if face != wildcard and face != before:
					choices.append(face)
			after = choices[rng.randi_range(0, choices.size()-1)]
			_set_item_wait(turn,card,4)
		Augments.Id.COPY:
			if target < 0 or target >= hand.size() or target == source or before == wildcard or hand[target] == wildcard:
				return false
			after = hand[target]
			_set_item_wait(turn,card,6)
		_:
			return false
	_replace_hand_tile(turn,source,after)
	hand.sort()
	augment_triggered.emit(turn, card, Augments.ITEMS[card], [before], [after])
	return true

func discard(tile: int, bench_slot := -1, locked_copy := false) -> bool:
	if listening(turn) and (tile != drawn or locked_copy):
		return false
	return _discard(tile,bench_slot,locked_copy,false)

func _discard(tile: int, bench_slot: int, locked_copy: bool, declare: bool) -> bool:
	if phase != Phase.DISCARD or not double_draws.is_empty() or not hands[turn].has(tile):
		return false
	if powers[turn].locked_tiles.has(tile):
		if hands[turn].count(tile) == powers[turn].locked_tiles.count(tile):
			locked_copy = true
		if locked_copy and not meld_discard:
			return false
	elif locked_copy:
		return false
	if bench_slot >= 0:
		if bench_slot >= powers[turn].bench.size() or powers[turn].bench[bench_slot] != tile:
			return false
		powers[turn].bench[bench_slot] = -1
	_remove_tile(turn, tile, locked_copy)
	_offer_discards([tile],declare)
	return true

func discard_pair(tiles: Array) -> bool:
	if listening(turn) and tiles != double_draws:
		return false
	return _discard_pair(tiles,false)

func _discard_pair(tiles: Array, declare: bool) -> bool:
	if phase != Phase.DISCARD or double_draws.is_empty() or tiles.size() != 2 or not _contains_tiles(hands[turn], tiles):
		return false
	if not meld_discard:
		var available: Array = hands[turn].duplicate()
		for face in powers[turn].locked_tiles:
			available.erase(face)
		if not _contains_tiles(available,tiles):
			return false
	for tile in tiles:
		var forced_lock: bool = hands[turn].count(tile) == powers[turn].locked_tiles.count(tile)
		_remove_tile(turn,tile,forced_lock)
	double_draws.clear()
	offered_pair = tiles.duplicate()
	_offer_discards(tiles,declare)
	return true

func _offer_discards(tiles: Array, declare: bool) -> void:
	if declare:
		powers[turn].listening = true
		powers[turn].bench.fill(-1)
	if has_card(turn,Augments.Id.SOLO):
		powers[turn].bonus += 10 * tiles.size()
	for card in cards_for(turn):
		if item_wait(turn,card) > 0:
			_set_item_wait(turn,card,maxi(0,item_wait(turn,card)-tiles.size()))
	meld_discard = false
	powers[turn].dance_can_self_draw = false
	rivers[turn].append_array(tiles)
	last_river_seat = turn
	opening_draw = false
	kong_draw = false
	last_play = seat_name(turn) + "打出" + "、".join(tiles.map(Tiles.title))
	offered = tiles[0]
	drawn = -1
	rob_kong = false
	phase = Phase.CLAIM
	tiles_discarded.emit(turn, tiles)

func can_see_hand(viewer: int, owner: int) -> bool:
	return viewer == owner or has_card(viewer, Augments.Id.OPEN_HAND) or has_card(owner, Augments.Id.OPEN_HAND)

func recommended_discards(seat: int) -> Array:
	if seat != turn or phase != Phase.DISCARD or not has_card(seat, Augments.Id.ORACLE):
		return []
	var visible := []
	var cards := []
	var seen_flowers := []
	for who in range(4):
		visible.append(hands[who] if can_see_hand(seat,who) else [])
		cards.append(cards_for(who).filter(func(card): return card in [Augments.Id.GUIDED_DRAW,Augments.Id.SOLO]))
		seen_flowers.append_array(flowers[who])
	var state := {"seat":seat, "dealer":dealer, "number":number, "joker":wildcard,
		"paired":not double_draws.is_empty(),"locks":[] if meld_discard else powers[seat].locked_tiles,
		"visible":visible, "counts":hands.map(func(hand): return hand.size()), "cards":cards,
		"melds":melds, "rivers":rivers, "seen_flowers":seen_flowers, "wall_size":wall.size()}
	if _oracle_state != state:
		_oracle_state = state.duplicate(true)
		_oracle_faces = Oracle.recommend(state,get_script())
	return _oracle_faces

func claims(seat: int) -> Array:
	var options := []
	if phase != Phase.CLAIM or seat == turn or has_card(seat, Augments.Id.SOLO):
		return options
	var faces := [offered]
	if not offered_pair.is_empty() and offered_pair[1] != offered:
		faces.append(offered_pair[1])
	for face: int in faces:
		var choices := _meld_claims(seat, hands[seat], face)
		if not _score(seat, face).is_empty():
			choices.push_front({"kind":"win"})
		for choice in choices:
			if not offered_pair.is_empty():
				choice.tile = face
			options.append(choice)
	return options

func _meld_claims(seat: int, hand: Array, face: int) -> Array:
	var options := []
	if listening(seat) or rob_kong or wall.is_empty():
		return options
	if hand.count(face) >= 3:
		options.append({"kind": "kong"})
	if hand.count(face) >= 2:
		options.append({"kind": "pung"})
	if seat == (turn + 1) % 4:
		for first in Tiles.chow_starts(hand, face):
			options.append({"kind": "chow", "first": first})
	return options

func own_kongs() -> Array:
	var options := []
	if phase != Phase.DISCARD or drawn < 0 or wall.is_empty() or powers[turn].dance_finished or listening(turn):
		return options
	for tile in range(34):
		if hands[turn].count(tile) >= 4:
			options.append({"kind": "concealed", "tile": tile})
	for meld in melds[turn]:
		if not has_card(turn, Augments.Id.SOLO) and meld.kind == "pung" and hands[turn].has(meld.tiles[0]):
			options.append({"kind": "added", "tile": meld.tiles[0]})
	return options

func declare_kong(option: Dictionary) -> bool:
	if not own_kongs().has(option):
		return false
	var tile: int = option.tile
	if option.kind == "added":
		offered = tile
		drawn = -1
		rob_kong = true
		phase = Phase.CLAIM
		last_play = seat_name(turn) + "申报补杠" + Tiles.title(tile)
	else:
		for i in range(4):
			_remove_tile(turn, tile)
		melds[turn].append({"kind": "concealed", "tiles": [tile, tile, tile, tile]})
		_on_meld(turn, melds[turn].back())
		last_play = seat_name(turn) + "暗杠"
		_draw(turn, true)
	return true

# Resolve all choices together. Equal priority follows distance from the discarder.
func resolve(choices: Dictionary, win_indices: Dictionary = {}) -> void:
	if phase != Phase.CLAIM:
		return
	var best := {"kind": "pass"}
	var claimant := -1
	var score := {}
	for distance in range(1, 4):
		var seat := (turn + distance) % 4
		var choice: Dictionary = choices.get(seat, {})
		var kind: String = choice.get("kind", "pass")
		if PRIORITY.get(kind, 0) <= PRIORITY[best.kind]:
			continue
		if has_card(seat, Augments.Id.SOLO):
			continue
		var face: int = choice.get("tile", offered)
		var target := choice.duplicate()
		if not offered_pair.is_empty():
			if not target.has("tile") or not offered_pair.has(face):
				continue
			target.erase("tile")
		if kind == "win":
			if target != {"kind":"win"}:
				continue
			score = _settlement_score(seat, face, win_indices.get(seat, -1))
			if score.is_empty():
				if win_indices.get(seat, -1) != -1 and not _score(seat, face).is_empty():
					return # Keep a valid win pending if the selected division is stale.
				continue
			best = choice
			claimant = seat
			break
		if _meld_claims(seat, hands[seat], face).has(target):
			best = choice
			claimant = seat
	offered = best.get("tile", offered)
	offered_pair.clear()
	if best.kind == "win":
		if rob_kong:
			_remove_tile(turn, offered)
		else:
			winning_river_index = rivers[turn].rfind(offered)
			rivers[turn].remove_at(winning_river_index)
		hands[claimant].append(offered)
		hands[claimant].sort()
		_finish_win(claimant, turn, score)
	elif rob_kong:
		for meld in melds[turn]:
			if meld.kind == "pung" and meld.tiles[0] == offered:
				meld.kind = "added"
				meld.tiles.append(offered)
				_on_meld(turn, meld)
				break
		_remove_tile(turn, offered)
		last_play = seat_name(turn) + "补杠" + Tiles.title(offered)
		_draw(turn, true)
	elif claimant == -1:
		_draw((turn + 1) % 4)
	else:
		rivers[turn].remove_at(rivers[turn].rfind(offered))
		last_river_seat = -1
		var tiles := [offered, offered, offered]
		if best.kind == "chow":
			tiles = [best.first, best.first + 1, best.first + 2]
		elif best.kind == "kong":
			tiles.append(offered)
		var from_hand := tiles.duplicate()
		from_hand.erase(offered)
		for tile in from_hand:
			_remove_tile(claimant, tile)
		if best.kind == "chow" and has_card(claimant, Augments.Id.GLUTTON):
			powers[claimant].bonus += offered % 9 + 1
		if has_card(turn, Augments.Id.TRICK_BAG) and not hands[turn].is_empty():
			var index := rng.randi_range(0, hands[turn].size() - 1)
			var before: int = hands[turn][index]
			_replace_hand_tile(turn,index,wildcard)
			hands[turn].sort()
			augment_triggered.emit(turn, Augments.Id.TRICK_BAG, "老千百宝袋 · 化为癞子", [before], [wildcard])
		melds[claimant].append({"kind": best.kind, "tiles": tiles})
		_on_meld(claimant, melds[claimant].back())
		turn = claimant
		last_play = seat_name(turn) + {"pung":"碰", "kong":"明杠", "chow":"吃"}[best.kind] + Tiles.title(offered)
		offered = -1
		drawn = -1
		phase = Phase.DISCARD
		if best.kind == "kong":
			_draw(turn, true)
		elif best.kind == "pung" and has_card(turn, Augments.Id.WORTH_WAITING) and not powers[turn].converted_after_pung:
			phase = Phase.CONVERT

func _on_meld(seat: int, meld: Dictionary) -> void:
	meld_discard = true
	meld_formed.emit(seat, meld)

func convert_to_wildcard(face: int, bench_slot := -1) -> bool:
	if phase != Phase.CONVERT or face < 0 or face >= 34:
		return false
	var slots: Array = powers[turn].bench
	if bench_slot < -1 or bench_slot >= slots.size() or (bench_slot >= 0 and slots[bench_slot] != face):
		return false
	# Equal copies are assigned to occupied slots in slot order, then to the visible hand.
	var copy := slots.count(face) if bench_slot == -1 else slots.slice(0,bench_slot).count(face)
	var index := -1
	for i in range(copy+1):
		index = hands[turn].find(face,index+1)
		if index < 0:
			return false
	_replace_hand_tile(turn,index,wildcard)
	hands[turn].sort()
	powers[turn].converted_after_pung = true
	phase = Phase.DISCARD
	augment_triggered.emit(turn, Augments.Id.WORTH_WAITING, "值得等待 · 化为癞子", [face], [wildcard])
	return true

func begin_carry() -> bool:
	if augment != Augments.Id.PATH or phase != Phase.FINISHED or number == 0:
		return false
	carry_pool = hands[0].duplicate()
	for meld in melds[0]:
		carry_pool.append_array(meld.tiles)
	phase = Phase.CARRY
	return true

func confirm_carry(selected: Array) -> bool:
	if phase != Phase.CARRY or (not selected.is_empty() and selected.size() != 5):
		return false
	if not _contains_tiles(carry_pool, selected):
		return false
	_deal(selected.duplicate())
	return true

func _finish_win(seat: int, payer: int, score: Dictionary) -> void:
	winner = seat
	winning_tile = drawn if payer == -1 else offered
	phase = Phase.FINISHED
	winning_score = score
	var fan: int = score.fan
	var method := "自摸" if payer == -1 else ("抢杠胡" if rob_kong else "点胡")
	result = "%s · %d 番" % [method, fan]
	for other in range(4):
		scores[other] += 24 if other == seat else -8
	if payer == -1:
		for other in range(4):
			scores[other] += fan * 3 if other == seat else -fan
		payment = "三家各付 %d 分，赢家共得 %d 分" % [fan + 8, (fan + 8) * 3]
	else:
		scores[seat] += fan
		scores[payer] -= fan
		payment = "%s付 %d 分，另外两家各付 8 分" % [seat_name(payer), fan + 8]
	hand_finished.emit()

# One hand's net transfers, independent of any scores carried in from earlier hands.
func hand_result() -> Dictionary:
	if phase != Phase.FINISHED or number == 0:
		return {}
	var delta := []
	for seat in range(4):
		delta.append(scores[seat] - opening_scores[seat])
	return {"winner":winner,"result":result,"delta":delta,"payment":payment,
		"details":winning_score.get("details",{}),"tile":winning_tile,
		"hand":[] if winner < 0 else hands[winner].duplicate()}

func _different_tile(old: int) -> int:
	var face := rng.randi_range(0, 32)
	return face + 1 if face >= old else face

func _contains_tiles(pool: Array, selected: Array) -> bool:
	var remaining := pool.duplicate()
	for face in selected:
		if not remaining.has(face):
			return false
		remaining.erase(face)
	return true

func reforge(selected: Array) -> bool:
	if phase != Phase.REFORGE or selected.size() > 7 or not _contains_tiles(hands[effect_seat], selected):
		return false
	var replacements := []
	var indices := []
	var remaining := hands[effect_seat].duplicate() as Array
	for face in selected:
		var index := remaining.find(face)
		remaining[index] = -1
		indices.append(index)
		var after := _different_tile(face)
		_replace_hand_tile(effect_seat,index,after)
		replacements.append(after)
	if not selected.is_empty():
		augment_triggered.emit(effect_seat, effect_card, "变形重组 · %d 张" % selected.size(), selected.duplicate(), replacements)
	var changes := _replace_hand_suits(effect_seat, indices)
	hands[effect_seat].sort()
	for change in changes:
		augment_triggered.emit(effect_seat,change[0],Augments.CARDS[change[0]].title,change[1],change[2])
	_next_opening_effect()
	return true

# Last Dance takes its draw first. Both exchange effects then swap one for one.
func exchange_pick(pool_index: int, hand_index := -1) -> bool:
	if phase != Phase.EXCHANGE or pool_index < 0 or pool_index >= powers[effect_seat].exchange_pool.size():
		return false
	var tile: int = powers[effect_seat].exchange_pool[pool_index]
	if needs_exchange_draw() and hand_index == -1:
		powers[effect_seat].exchange_pool.remove_at(pool_index)
		hands[effect_seat].append(tile)
		drawn = tile
	elif not needs_exchange_draw() and hand_index >= 0 and hand_index < hands[effect_seat].size():
		var outgoing: int = hands[effect_seat][hand_index]
		_replace_hand_tile(effect_seat,hand_index,tile)
		powers[effect_seat].exchange_pool[pool_index] = outgoing
		if effect_card == Augments.Id.LAST_DANCE:
			drawn = tile
	else:
		return false
	hands[effect_seat].sort()
	powers[effect_seat].exchange_pool.sort_custom(func(a: int, b: int):
		return (-1 if a == wildcard else a) < (-1 if b == wildcard else b))
	return true

func needs_exchange_draw() -> bool:
	return effect_card == Augments.Id.LAST_DANCE and drawn < 0

func finish_exchange() -> bool:
	if phase != Phase.EXCHANGE or needs_exchange_draw():
		return false
	if effect_card == Augments.Id.GRAB_BAG:
		powers[effect_seat].exchange_pool.clear()
		_next_opening_effect()
		return true
	# Insert unused tiles back at random positions; keep the rest of the wall in order.
	for face in powers[effect_seat].exchange_pool:
		wall.insert(rng.randi_range(0, wall.size()), face)
	powers[effect_seat].exchange_pool.clear()
	hands[effect_seat].sort()
	phase = Phase.DISCARD
	powers[effect_seat].dance_finished = true
	powers[effect_seat].dance_can_self_draw = true
	augment_triggered.emit(effect_seat, effect_card, "舞毕 · 可自摸或出牌", [], [drawn])
	return true

func set_bench(slot: int, face: int, seat := 0) -> bool:
	if not has_card(seat, Augments.Id.PANDORA) or slot < 0 or slot >= powers[seat].bench.size():
		return false
	if face == -1:
		powers[seat].bench[slot] = -1
		return true
	if listening(seat) or phase not in [Phase.DISCARD, Phase.CLAIM]:
		return false
	if face < 0 or face > 33 or hands[seat].count(face) <= powers[seat].bench.count(face):
		return false
	powers[seat].bench[slot] = face
	return true

func _roll_bench(seat := 0) -> void:
	var before := []
	var after := []
	for i in range(powers[seat].bench.size()):
		var old: int = powers[seat].bench[i]
		if old >= 0:
			var face := _different_tile(old)
			hands[seat].erase(old)
			var locks: Array = powers[seat].locked_tiles
			if locks.count(old) > hands[seat].count(old):
				locks[locks.find(old)] = face
			powers[seat].bench[i] = face
			before.append(old)
			after.append(face)
	hands[seat].append_array(after)
	hands[seat].sort()
	if not after.is_empty():
		augment_triggered.emit(seat, Augments.Id.PANDORA, "备战席 · 轮转", before, after)

func _replace_hand_tile(seat: int, index: int, after: int) -> void:
	var hand: Array = hands[seat]
	var before: int = hand[index]
	if after == before:
		return
	var copy := hand.slice(0,index).count(before)
	var power: Dictionary = powers[seat]
	var lock_index: int = power.locked_tiles.find(before)
	if copy < power.locked_tiles.count(before):
		power.locked_tiles[lock_index] = after
	var bench_copy := copy
	for slot in range(power.bench.size()):
		if power.bench[slot] == before:
			if bench_copy == 0:
				power.bench[slot] = after
				break
			bench_copy -= 1
	if seat == turn and phase == Phase.DISCARD:
		if index == hand.rfind(drawn):
			drawn = after
		var right := hand.count(before)-1-copy
		for i in range(double_draws.size()-1,-1,-1):
			if double_draws[i] == before:
				if right == 0:
					double_draws[i] = after
					break
				right -= 1
	hand[index] = after

func _remove_tile(seat: int, face: int, use_lock := true) -> void:
	hands[seat].erase(face)
	if use_lock:
		powers[seat].locked_tiles.erase(face)
	if powers[seat].bench.has(face) and hands[seat].count(face) < powers[seat].bench.count(face):
		powers[seat].bench[powers[seat].bench.find(face)] = -1

# These plans use only the bot's own tiles, exposed groups and the wall count.
enum BotPattern { STANDARD, SEVEN_PAIRS, ALL_PUNGS, PURE_SUIT, MIXED_SUIT }

func _bot_plan(seat: int) -> Dictionary:
	var plan := {"pattern":BotPattern.STANDARD, "suit":-1}
	if wall.size() < 24 or powers[seat].dance_finished:
		return plan
	var pairs := 0
	var sets := 0
	var paired_faces := 0
	var suits := [0,0,0,0]
	var exposed := [0,0,0,0]
	var chow := false
	var counts := Tiles.counts(hands[seat])
	for tile in range(34):
		if tile == wildcard:
			continue
		var n := counts[tile]
		suits[tile / 9] += n
		pairs += n / 2
		paired_faces += int(n >= 2)
		sets += int(n >= 3)
	for meld in melds[seat]:
		var family: int = int(meld.tiles[0]) / 9
		exposed[family] += 1
		suits[family] += 3
		chow = chow or meld.kind == "chow"
		sets += int(meld.kind != "chow")
	var suit := 0
	for i in [1,2]:
		if suits[i] > suits[suit]:
			suit = i
	var suit_allowed: bool = exposed[suit] + exposed[3] == melds[seat].size()
	if suit_allowed and exposed[3] == 0 and suits[suit] >= 9:
		plan.pattern = BotPattern.PURE_SUIT
		plan.suit = suit
	elif melds[seat].is_empty() and pairs >= 4 and (sets <= 1 or pairs >= 5):
		plan.pattern = BotPattern.SEVEN_PAIRS
	elif not chow and sets >= 1 and paired_faces + melds[seat].size() >= 4:
		plan.pattern = BotPattern.ALL_PUNGS
	elif suit_allowed and suits[suit] >= 6 and suits[3] >= 2 and suits[suit] + suits[3] >= 10:
		plan.pattern = BotPattern.MIXED_SUIT
		plan.suit = suit
	return plan

func _bot_wants_suit(plan: Dictionary, tile: int) -> bool:
	return tile / 9 == plan.suit or (plan.pattern == BotPattern.MIXED_SUIT and tile >= 27)

func bot_kongs() -> Array:
	var options := own_kongs()
	if options.is_empty():
		return options
	var plan := _bot_plan(turn)
	if plan.pattern == BotPattern.SEVEN_PAIRS:
		return []
	if plan.suit >= 0:
		return options.filter(func(option): return _bot_wants_suit(plan,option.tile))
	return options

func bot_claim(seat: int) -> Dictionary:
	var options := claims(seat)
	if options.is_empty():
		return {}
	var plan := _bot_plan(seat)
	var best := {}
	var best_fan := -1
	for option in options:
		var face: int = option.get("tile",offered)
		if option.kind == "win":
			var fan: int = _score(seat,face).fan
			if fan < BOT_MIN_FAN:
				continue
			if fan > best_fan:
				best = option
				best_fan = fan
			continue
		if plan.pattern == BotPattern.SEVEN_PAIRS or (plan.pattern == BotPattern.ALL_PUNGS and option.kind == "chow"):
			continue
		if plan.suit >= 0 and not _bot_wants_suit(plan,face):
			continue
		if PRIORITY[option.kind] > PRIORITY.get(best.get("kind", "pass"), 0):
			best = option
	return best

func bot_discard(exclude_one := -1) -> int:
	var hand: Array = hands[turn]
	if exclude_one >= 0:
		hand = hand.duplicate()
		hand.erase(exclude_one)
	var count := Tiles.counts(hand)
	var playable := hand
	if not meld_discard and not powers[turn].locked_tiles.is_empty():
		playable = hand.duplicate()
		for face in powers[turn].locked_tiles:
			playable.erase(face)
	if has_card(turn, Augments.Id.ORACLE):
		var hints := recommended_discards(turn).duplicate()
		if exclude_one >= 0:
			hints.erase(exclude_one)
		for hint in hints:
			if playable.has(hint):
				return hint
	var plan := _bot_plan(turn)
	var avoid_wildcard := playable.count(wildcard) < playable.size()
	var lowest := INF
	var selected: int = playable[0]
	for tile: int in playable:
		if tile == wildcard and avoid_wildcard:
			continue
		var value := float(count[tile] - 1) * 3.0
		if plan.suit >= 0 and _bot_wants_suit(plan,tile):
			value += 6.0
		if plan.pattern == BotPattern.SEVEN_PAIRS:
			value = 8.0 if count[tile] % 2 == 0 else 0.0
		elif tile < 27 and plan.pattern != BotPattern.ALL_PUNGS:
			for offset in [-2, -1, 1, 2]:
				var other: int = tile + offset
				if other >= 0 and other < 27 and other / 9 == tile / 9 and count[other] > 0:
					value += 1.5 if absi(offset) == 1 else 0.7
		value += rng.randf() * 0.2
		if value < lowest:
			lowest = value
			selected = tile
	return selected
