extends RefCounted

signal opening_dealt(player_tiles: Array)
signal tile_drawn(seat: int, tile: int)
signal meld_formed(seat: int, meld: Dictionary)

const Tiles = preload("res://game/tiles.gd")
const Scoring = preload("res://game/scoring.gd")
enum Phase { DISCARD, CLAIM, FINISHED }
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
var dealer := 0
var number := 0
var turn := 0
var phase := Phase.FINISHED
var drawn := -1
var offered := -1
var rob_kong := false
var winner := -1
var result := ""
var wildcard := -1
var winning_score := {}
var payment := ""
var last_play := ""
var last_river_seat := -1

func seat_name(seat: int) -> String:
	return Tiles.WINDS[posmod(seat - dealer, 4)] + ("家（你）" if seat == 0 else "家")

func start_hand() -> void:
	dealer = number % 4
	number += 1
	winner = -1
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
	for i in range(13):
		for seat in range(4):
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
	_draw(dealer)
	opening_draw = true
	last_play = seat_name(dealer) + "坐庄"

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
	turn = seat
	offered = -1
	rob_kong = false
	opening_draw = false
	kong_draw = supplement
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
	return phase == Phase.DISCARD and drawn >= 0 and not _score(turn).is_empty()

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
	return Scoring.evaluate(hand, melds[seat], wildcard, win, flags, posmod(seat-dealer,4), round_wind(), flowers[seat].size(), list_options)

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
	if phase != Phase.DISCARD or drawn < 0:
		return false
	var score := _settlement_score(turn, -1, option)
	if score.is_empty():
		return false
	_finish_win(turn, -1, score)
	return true

func discard(tile: int) -> bool:
	if phase != Phase.DISCARD or not hands[turn].has(tile):
		return false
	hands[turn].erase(tile)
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
	if rob_kong or wall.is_empty():
		return options
	if hand.count(offered) == 3 and not wall.is_empty():
		options.append({"kind": "kong"})
	if hand.count(offered) >= 2:
		options.append({"kind": "pung"})
	if seat == (turn + 1) % 4:
		for first in Tiles.chow_starts(hand, offered):
			options.append({"kind": "chow", "first": first})
	return options

func own_kongs() -> Array:
	var options := []
	if phase != Phase.DISCARD or drawn < 0 or wall.is_empty():
		return options
	for tile in range(34):
		if hands[turn].count(tile) == 4:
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
			hands[turn].erase(tile)
		melds[turn].append({"kind": "concealed", "tiles": [tile, tile, tile, tile]})
		meld_formed.emit(turn, melds[turn].back())
		last_play = seat_name(turn) + "暗杠"
		_draw(turn, true)
	return true

# Resolve all choices together. Equal priority follows distance from the discarder.
func resolve(choices: Dictionary, win_indices: Dictionary = {}) -> void:
	if phase != Phase.CLAIM:
		return
	var best := {"kind": "pass"}
	var claimant := -1
	for distance in range(1, 4):
		var seat := (turn + distance) % 4
		var choice: Dictionary = choices.get(seat, {})
		if claims(seat).has(choice) and PRIORITY[choice.kind] > PRIORITY[best.kind]:
			best = choice
			claimant = seat
	if best.kind == "win":
		var score := _settlement_score(claimant, offered, win_indices.get(claimant, -1))
		if score.is_empty():
			return
		if rob_kong:
			hands[turn].erase(offered)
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
				meld_formed.emit(turn, meld)
				break
		hands[turn].erase(offered)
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
			hands[claimant].erase(tile)
		melds[claimant].append({"kind": best.kind, "tiles": tiles})
		meld_formed.emit(claimant, melds[claimant].back())
		turn = claimant
		last_play = seat_name(turn) + {"pung":"碰", "kong":"明杠", "chow":"吃"}[best.kind] + Tiles.title(offered)
		offered = -1
		drawn = -1
		phase = Phase.DISCARD
		if best.kind == "kong":
			_draw(turn, true)

func _finish_win(seat: int, payer: int, score: Dictionary) -> void:
	winner = seat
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

func bot_claim(seat: int) -> Dictionary:
	var options := claims(seat)
	return {} if options.is_empty() else options[0]

func bot_discard() -> int:
	var hand: Array = hands[turn]
	var count := Tiles.counts(hand)
	var lowest := INF
	var selected: int = hand[0]
	for tile: int in hand:
		if tile == wildcard and count[tile] < hand.size():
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
