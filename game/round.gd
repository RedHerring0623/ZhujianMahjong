extends RefCounted

signal opening_dealt(player_tiles: Array)
signal tile_drawn(seat: int, tile: int)
signal meld_formed(seat: int, meld: Dictionary)
signal augment_triggered(id: int, caption: String, old_tiles: Array, new_tiles: Array)

const Tiles = preload("res://game/tiles.gd")
const Scoring = preload("res://game/scoring.gd")
const Augments = preload("res://game/augments.gd")
enum Phase { DISCARD, CLAIM, FINISHED, REFORGE, EXCHANGE, CARRY, CONVERT }
const PRIORITY := {"pass": 0, "chow": 1, "pung": 2, "kong": 2, "win": 3}

var rng := RandomNumberGenerator.new()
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
var rob_kong := false
var winner := -1
var winning_tile := -1
var result := ""
var wildcard := -1
var winning_score := {}
var payment := ""
var last_play := ""
var last_river_seat := -1
var augment := Augments.Id.NONE
var active_draws := 0
var dance_finished := false
var dance_can_self_draw := false
var exchange_pool: Array = []
var bench := [-1, -1]

# Only generated opening copies are locked. Equal faces drawn later stay free.
var locked_tiles: Array = []
var meld_discard := false
var converted_after_pung := false
var carry_pool: Array = []

func seat_name(seat: int) -> String:
	return Tiles.WINDS[posmod(seat - dealer, 4)] + ("家（你）" if seat == 0 else "家")

func start_hand() -> void:
	_deal([])

func _deal(carried: Array) -> void:
	locked_tiles.clear()
	meld_discard = false
	converted_after_pung = false
	carry_pool.clear()
	active_draws = 0
	dance_finished = false
	dance_can_self_draw = false
	exchange_pool.clear()
	bench = [-1, -1]
	drawn = -1
	kong_draw = false
	opening_draw = false
	dealer = number % 4
	number += 1
	winner = -1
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
	var gifts := carried if augment == Augments.Id.PATH else Augments.opening_tiles(augment, rng, wildcard)
	if Augments.SUITS.has(augment):
		locked_tiles.assign(gifts)
	for i in range(13):
		for seat in range(4):
			if seat == 0 and i < gifts.size():
				hands[seat].append(gifts[i])
			else:
				hands[seat].append(wall.pop_back())
	for offset in range(4):
		var seat := (dealer + offset) % 4
		for tile: int in hands[seat].duplicate():
			if tile >= 34:
				flowers[seat].append(tile)
				hands[seat].erase(tile)
				hands[seat].append(_take_tile(seat, true))
	opening_dealt.emit(hands[0].duplicate())
	for hand in hands:
		hand.sort()
	if not gifts.is_empty():
		augment_triggered.emit(augment, Augments.CARDS[augment].title + " · 起手", [], gifts)
	turn = dealer
	last_play = seat_name(dealer) + "坐庄"
	if augment == Augments.Id.GRAB_BAG:
		for i in range(5):
			exchange_pool.append(rng.randi_range(0, 26) if i < 3 else rng.randi_range(27, 33))
		phase = Phase.EXCHANGE
		augment_triggered.emit(augment, "大百宝袋 · 换牌区", [], exchange_pool.duplicate())
		return
	if augment == Augments.Id.REFORGE:
		phase = Phase.REFORGE
		return
	_opening_pickup()

func _opening_pickup() -> void:
	_draw(dealer)
	opening_draw = true

func _take_tile(seat: int, from_tail: bool) -> int:
	while not wall.is_empty():
		var tile: int = wall.pop_front() if from_tail else wall.pop_back()
		if tile < 34:
			return tile
		flowers[seat].append(tile)
		from_tail = true
		kong_draw = false
	return -1

func _draw(seat: int, supplement := false) -> void:
	if seat == 0 and not supplement and dance_finished:
		seat = 1
	turn = seat
	offered = -1
	rob_kong = false
	opening_draw = false
	kong_draw = supplement
	if seat == 0 and not supplement:
		active_draws += 1
		if augment == Augments.Id.PANDORA:
			_roll_bench()
		if augment == Augments.Id.LAST_DANCE and active_draws == 8:
			for i in range(20):
				var face := _take_tile(seat, false)
				if face < 0:
					break
				exchange_pool.append(face)
			if not exchange_pool.is_empty():
				drawn = -1
				phase = Phase.EXCHANGE
				augment_triggered.emit(augment, "最后一舞 · 展开 %d 张" % exchange_pool.size(), [], exchange_pool.duplicate())
				return
	drawn = _take_tile(seat, supplement)
	if drawn < 0:
		phase = Phase.FINISHED
		result = "牌墙摸尽 · 流局"
		return
	hands[seat].append(drawn)
	hands[seat].sort()
	phase = Phase.DISCARD
	tile_drawn.emit(seat, drawn)

func can_self_win() -> bool:
	return phase == Phase.DISCARD and drawn >= 0 and not (turn == 0 and dance_finished and not dance_can_self_draw) and not _score(turn).is_empty()

func _score(seat: int, extra := -1, list_options := false) -> Dictionary:
	var hand: Array = hands[seat] if extra < 0 else hands[seat] + [extra]
	var win := drawn if extra < 0 else extra
	var flags := Scoring.SELF_DRAW if extra < 0 else 0
	if wall.is_empty():
		flags |= Scoring.LAST_WALL
	if (extra < 0 and kong_draw) or (extra >= 0 and rob_kong):
		flags |= Scoring.KONG
	if extra < 0 and opening_draw:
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
	if seat == 0 and not score.is_empty():
		Augments.apply_win_bonus(augment, score, wall.size(), hand, melds[seat])
	return score

func wildcard_win_options(seat: int) -> Array:
	var extra := -1
	if phase == Phase.CLAIM and seat != turn:
		extra = offered
	elif phase != Phase.DISCARD or seat != turn or drawn < 0:
		return []
	if wildcard < 0 or (not hands[seat].has(wildcard) and extra != wildcard):
		return []
	return _score(seat, extra, true).get("options", [])

func _settlement_score(seat: int, extra: int, option: int) -> Dictionary:
	if option == -1:
		return _score(seat, extra)
	var options := wildcard_win_options(seat)
	return options[option] if option >= 0 and option < options.size() else {}

func round_wind() -> int:
	return maxi(number-1, 0) / 4 % 4

func self_win(option := -1) -> bool:
	if phase != Phase.DISCARD or drawn < 0 or (turn == 0 and dance_finished and not dance_can_self_draw):
		return false
	var score := _settlement_score(turn, -1, option)
	if score.is_empty():
		return false
	_finish_win(turn, -1, score)
	return true

func discard(tile: int, bench_slot := -1, locked_copy := false) -> bool:
	if phase != Phase.DISCARD or not hands[turn].has(tile):
		return false
	if turn == 0 and locked_tiles.has(tile):
		if hands[0].count(tile) == locked_tiles.count(tile):
			locked_copy = true
		if locked_copy and not meld_discard:
			return false
	elif locked_copy:
		return false
	if bench_slot >= 0:
		if turn != 0 or bench_slot >= bench.size() or bench[bench_slot] != tile:
			return false
		bench[bench_slot] = -1
	_remove_tile(turn, tile, locked_copy)
	meld_discard = false
	if turn == 0:
		dance_can_self_draw = false
	rivers[turn].append(tile)
	last_river_seat = turn
	opening_draw = false
	kong_draw = false
	last_play = seat_name(turn) + "打出" + Tiles.title(tile)
	offered = tile
	drawn = -1
	rob_kong = false
	phase = Phase.CLAIM
	return true

func claims(seat: int) -> Array:
	var options := []
	if phase != Phase.CLAIM or seat == turn:
		return options
	var hand: Array = hands[seat]
	if not _score(seat, offered).is_empty():
		options.append({"kind": "win"})
	options.append_array(_meld_claims(seat, hand))
	return options

func _meld_claims(seat: int, hand: Array) -> Array:
	var options := []
	if rob_kong or wall.is_empty():
		return options
	if hand.count(offered) >= 3:
		options.append({"kind": "kong"})
	if hand.count(offered) >= 2:
		options.append({"kind": "pung"})
	if seat == (turn + 1) % 4:
		for first in Tiles.chow_starts(hand, offered):
			options.append({"kind": "chow", "first": first})
	return options

func own_kongs() -> Array:
	var options := []
	if phase != Phase.DISCARD or drawn < 0 or wall.is_empty() or (turn == 0 and dance_finished):
		return options
	for tile in range(34):
		if hands[turn].count(tile) >= 4:
			options.append({"kind": "concealed", "tile": tile})
	for meld in melds[turn]:
		if meld.kind == "pung" and hands[turn].has(meld.tiles[0]):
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
		if kind == "win":
			if choice != {"kind":"win"}:
				continue
			score = _settlement_score(seat, offered, win_indices.get(seat, -1))
			if score.is_empty():
				if win_indices.get(seat, -1) != -1 and not _score(seat, offered).is_empty():
					return # Keep a valid win pending if the selected division is stale.
				continue
			best = choice
			claimant = seat
			break
		if _meld_claims(seat, hands[seat]).has(choice):
			best = choice
			claimant = seat
	if best.kind == "win":
		if rob_kong:
			_remove_tile(turn, offered)
		else:
			rivers[turn].pop_back()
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
		rivers[turn].pop_back()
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
		melds[claimant].append({"kind": best.kind, "tiles": tiles})
		_on_meld(claimant, melds[claimant].back())
		turn = claimant
		last_play = seat_name(turn) + {"pung":"碰", "kong":"明杠", "chow":"吃"}[best.kind] + Tiles.title(offered)
		offered = -1
		drawn = -1
		phase = Phase.DISCARD
		if best.kind == "kong":
			_draw(turn, true)
		elif best.kind == "pung" and turn == 0 and augment == Augments.Id.WORTH_WAITING and not converted_after_pung:
			phase = Phase.CONVERT

func _on_meld(seat: int, meld: Dictionary) -> void:
	meld_discard = seat == 0
	meld_formed.emit(seat, meld)

func convert_to_wildcard(face: int) -> bool:
	if phase != Phase.CONVERT or not hands[0].has(face):
		return false
	hands[0].erase(face)
	hands[0].append(wildcard)
	hands[0].sort()
	converted_after_pung = true
	phase = Phase.DISCARD
	augment_triggered.emit(augment, "值得等待 · 化为癞子", [face], [wildcard])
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
	if phase != Phase.REFORGE or selected.size() > 7 or not _contains_tiles(hands[0], selected):
		return false
	var replacements := []
	for face in selected:
		hands[0].erase(face)
		replacements.append(_different_tile(face))
	hands[0].append_array(replacements)
	hands[0].sort()
	if not selected.is_empty():
		augment_triggered.emit(augment, "变形重组 · %d 张" % selected.size(), selected.duplicate(), replacements)
	_opening_pickup()
	return true

# Last Dance takes its draw first. Both exchange effects then swap one for one.
func exchange_pick(pool_index: int, hand_index := -1) -> bool:
	if phase != Phase.EXCHANGE or pool_index < 0 or pool_index >= exchange_pool.size():
		return false
	var tile: int = exchange_pool[pool_index]
	if needs_exchange_draw() and hand_index == -1:
		exchange_pool.remove_at(pool_index)
		hands[0].append(tile)
		drawn = tile
	elif not needs_exchange_draw() and hand_index >= 0 and hand_index < hands[0].size():
		var outgoing: int = hands[0][hand_index]
		hands[0][hand_index] = tile
		exchange_pool[pool_index] = outgoing
		if augment == Augments.Id.LAST_DANCE:
			drawn = tile
	else:
		return false
	hands[0].sort()
	exchange_pool.sort_custom(func(a: int, b: int):
		return (-1 if a == wildcard else a) < (-1 if b == wildcard else b))
	return true

func needs_exchange_draw() -> bool:
	return augment == Augments.Id.LAST_DANCE and drawn < 0

func finish_exchange() -> bool:
	if phase != Phase.EXCHANGE or needs_exchange_draw():
		return false
	if augment == Augments.Id.GRAB_BAG:
		exchange_pool.clear()
		_opening_pickup()
		return true
	# Insert unused tiles back at random positions; keep the rest of the wall in order.
	for face in exchange_pool:
		wall.insert(rng.randi_range(0, wall.size()), face)
	exchange_pool.clear()
	hands[0].sort()
	phase = Phase.DISCARD
	dance_finished = true
	dance_can_self_draw = true
	augment_triggered.emit(augment, "舞毕 · 可自摸或出牌", [], [drawn])
	return true

func set_bench(slot: int, face: int) -> bool:
	if augment != Augments.Id.PANDORA or phase not in [Phase.DISCARD, Phase.CLAIM] or slot < 0 or slot > 1:
		return false
	if face != -1 and (face < 0 or face > 33 or hands[0].count(face) <= bench.count(face)):
		return false
	bench[slot] = face
	return true

func _roll_bench() -> void:
	var before := []
	var after := []
	for i in range(bench.size()):
		var old: int = bench[i]
		if old >= 0:
			var face := _different_tile(old)
			hands[0].erase(old)
			bench[i] = face
			before.append(old)
			after.append(face)
	hands[0].append_array(after)
	hands[0].sort()
	if not after.is_empty():
		augment_triggered.emit(augment, "备战席 · 轮转", before, after)

func _remove_tile(seat: int, face: int, use_lock := true) -> void:
	hands[seat].erase(face)
	if seat == 0 and use_lock:
		locked_tiles.erase(face)
	if seat == 0 and bench.has(face) and hands[0].count(face) < bench.count(face):
		bench[bench.find(face)] = -1

func bot_claim(seat: int) -> Dictionary:
	var options := claims(seat)
	return {} if options.is_empty() else options[0]

func bot_discard() -> int:
	var hand: Array = hands[turn]
	var count := Tiles.counts(hand)
	var playable := hand
	if turn == 0 and not meld_discard and not locked_tiles.is_empty():
		playable = hand.duplicate()
		for face in locked_tiles:
			playable.erase(face)
	var avoid_wildcard := playable.count(wildcard) < playable.size()
	var lowest := INF
	var selected: int = playable[0]
	for tile: int in playable:
		if tile == wildcard and avoid_wildcard:
			continue
		var value := float(count[tile] - 1) * 3.0
		if tile < 27:
			for offset in [-2, -1, 1, 2]:
				var other: int = tile + offset
				if other >= 0 and other < 27 and other / 9 == tile / 9 and count[other] > 0:
					value += 1.5 if absi(offset) == 1 else 0.7
		value += rng.randf() * 0.2
		if value < lowest:
			lowest = value
			selected = tile
	return selected
