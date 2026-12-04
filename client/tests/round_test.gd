extends SceneTree

const Round = preload("res://game/round.gd")
const Tiles = preload("res://game/tiles.gd")
var failures := 0
var checks := 0

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		if failures <= 12:
			printerr("FAIL: ", description)

func _initialize() -> void:
	var hand := [0,1,2, 9,10,11, 18,19,20, 27,27,27, 31,31]
	check(Tiles.win_type(hand, 0) != "", "ordinary win with honors")
	hand[10] = 28
	hand[11] = 29
	check(Tiles.win_type(hand, 0) == "", "winds cannot form a chow")
	check(Tiles.win_type([0,0,1,1,2,2,6,6,13,13,24,24,33,33], 0) == "七对", "seven pairs")
	check(Tiles.win_type([0,0,0,0,1,1,2,2,11,11,22,22,33,33], 0) == "七对", "quad as two pairs")
	check(Tiles.win_type([0,0], 0) == "", "missing melds")
	check(Tiles.win_type([0,0], 4) != "", "pair after four melds")
	check(Tiles.chow_starts([7,8,10,11], 9) == [9], "suit boundary")
	check(Tiles.chow_starts([0,1,3,4], 2) == [0,1,2], "three chow choices")
	_test_listen()
	_test_claims()
	_test_bot_plans()
	_test_bot_fan_boundary()
	_test_kongs()
	_test_finish()
	var wins := 0
	var draws := 0
	for seed_value in range(150):
		var g := Round.new()
		g.rng.seed = seed_value
		g.start_hand()
		check(g.hands[0].size() == 14 and g.wall.size() + g.flowers[0].size() + g.flowers[1].size() + g.flowers[2].size() + g.flowers[3].size() == 91, "opening deal")
		var steps := 0
		while g.phase != Round.Phase.FINISHED and steps < 400:
			if g.phase == Round.Phase.CLAIM:
				var choices := {}
				for seat in range(4):
					choices[seat] = g.bot_claim(seat)
				g.resolve(choices)
			elif g.can_self_win(Round.BOT_MIN_FAN):
				g.self_win()
			elif not g.bot_kongs().is_empty():
				g.declare_kong(g.bot_kongs()[0])
			else:
				g.discard(g.bot_discard())
			_assert_tiles(g, seed_value)
			steps += 1
		check(g.phase == Round.Phase.FINISHED, "game terminates seed %d" % seed_value)
		check(g.scores.reduce(func(a,b): return a+b, 0) == 0, "zero-sum score")
		if g.winner == -1:
			draws += 1
		else:
			check(g.winning_score.fan >= Round.BOT_MIN_FAN, "every simulated bot win meets eight fan")
			wins += 1
		var scores := g.scores.duplicate()
		g.start_hand()
		check(g.dealer == 1 and g.hands[1].size() == 14 and scores == g.scores, "next dealer and persistent scores")
	print("Simulated 150 complete hands: %d wins, %d draws. %d checks, %d failures." % [wins, draws, checks, failures])
	quit(1 if failures else 0)

func _assert_tiles(g, seed_value: int) -> void:
	var all_tiles: Array = g.wall.duplicate()
	for seat in range(4):
		all_tiles.append_array(g.hands[seat])
		all_tiles.append_array(g.rivers[seat])
		all_tiles.append_array(g.flowers[seat])
		for meld in g.melds[seat]:
			all_tiles.append_array(meld.tiles)
		if g.phase != Round.Phase.FINISHED:
			var extra: int = int(seat == g.turn and (g.phase == Round.Phase.DISCARD or g.rob_kong))
			check(g.hands[seat].size() == 13 + extra - 3*g.melds[seat].size(), "hand length seed %d" % seed_value)
	var counts := PackedInt32Array()
	counts.resize(42)
	for tile in all_tiles:
		counts[tile] += 1
	check(all_tiles.size() == 144 and counts.slice(0,34).count(4) == 34 and counts.slice(34).count(1) == 8, "tile conservation seed %d" % seed_value)

func _test_listen() -> void:
	var g := Round.new()
	g.wildcard = 33
	g.phase = Round.Phase.DISCARD
	g.wall = [30,30,0]
	var base := [1,2,9,10,11,18,19,20,27,27,27,31,31]
	g.hands[0] = base + [28]
	g.drawn = 28
	g.locked_tiles = [28]
	check(not g.declare_listen(0,[28]) and not g.listening(0), "locked discard cannot declare ready")
	g.locked_tiles.clear()
	check(not g.declare_listen(1,[28]) and g.declare_listen(0,[28]), "only the active player can declare a valid discard")
	check(g.hands[0] == base and g.listening(0),"declaration keeps the selected waiting hand")
	g._draw(0)
	check(g.can_self_win() and g.own_kongs().is_empty(), "winning pickup still available after declaration")
	check(not g.discard(31) and g.discard_pickup() and g.hands[0] == base,"passing discards only the winning pickup")
	g.turn = 3
	g.offered = 27
	check(g.claims(0).is_empty(), "ready player passes a non-winning pung")
	g.offered = 0
	check(g.claims(0) == [{"kind":"win"}], "ready player can take or pass a discard win")
	g.start_hand()
	check(not g.listening(0),"next hand resets the declaration")
	g.phase = Round.Phase.DISCARD
	g.turn = 0
	g.hands[0] = base + [8,8]
	g.double_draws = [8,8]
	g.drawn = 8
	check(g.declare_listen(0,[8,8]) and g.hands[0] == base, "heroic declaration discards two physical copies")
	g.augment = g.Augments.Id.HEROIC
	g.wall = [29,30]
	g._draw(0)
	check(not g.discard_pair([31,31]) and g.discard_pickup() and g.hands[0] == base, "heroic auto-discard keeps both old pairs")

func _test_claims() -> void:
	var g := Round.new()
	g.phase = Round.Phase.DISCARD
	g.hands = [[2],[0,1,8],[2,2,5],[0,1,4]]
	g.wall = [24,25]
	check(not g.discard(31), "cannot discard unheld tile")
	g.discard(2)
	check(not g.claims(3).has({"kind":"chow","first":0}), "only the next seat can chow")
	g.resolve({1:{"kind":"chow","first":0}, 2:{"kind":"pung"}})
	check(g.turn == 2 and g.melds[2][0].tiles == [2,2,2] and g.rivers[0].is_empty() and g.drawn == -1, "pung beats chow")
	g.hands = [[2],[0,1,8],[2,2,5],[4]]
	g.turn = 0
	g.discard(2)
	g.resolve({1:{"kind":"chow","first":0}})
	check(g.turn == 1 and g.hands[1] == [8] and g.melds[1][0].tiles == [0,1,2], "chow consumes matching tiles")
	var waiting := [0,1,9,10,11,18,19,20,27,27,27,31,31]
	g = Round.new()
	g.phase = Round.Phase.DISCARD
	g.hands = [[2],[2,2],waiting.duplicate(),[0,1,12,13,14,21,22,23,28,28,28,32,32]]
	g.discard(2)
	g.resolve({1:{"kind":"pung"},2:{"kind":"win"},3:{"kind":"win"}})
	var fan: int = g.winning_score.get("fan", 0)
	check(g.winner == 2 and fan >= 8 and g.scores == [-8-fan,-8,24+fan,-8], "win priority and closest winner")

func _test_bot_plans() -> void:
	var g := Round.new()
	g.wall.resize(60)
	g.wall.fill(22)
	g.turn = 1
	g.phase = Round.Phase.DISCARD
	g.hands[1] = [0,0,0,0,8,8,11,11,21,21,5,16,28,33]
	g.drawn = 33
	check(not g.own_kongs().is_empty() and g.bot_kongs().is_empty(), "keep a concealed quad as two pairs for seven pairs")
	check(g.hands[1].count(g.bot_discard()) == 1, "seven pairs discards a single")
	g.hands[1] = [0,1,2,3,4,5,6,7,8,9,10,11,18,33]
	check(g.bot_discard() >= 9, "preserve the dominant suit")
	g.turn = 0
	g.phase = Round.Phase.CLAIM
	g.offered = 11
	g.hands[1] = [0,1,2,3,4,5,6,7,8,9,10,27,29]
	check(not g.claims(1).is_empty() and g.bot_claim(1).is_empty(), "reject an off-suit chow with a flush in reach")
	g.hands[1] = [0,1,2,3,4,5,7,7,7,9,10,11,16]
	g.offered = 16
	check(g.claims(1).has({"kind":"win"}) and g.bot_claim(1).is_empty(), "pass a low discard win early with a plausible flush")
	g.wall.resize(12)
	check(g.bot_claim(1).is_empty(), "bots still pass a sub-eight-fan win near the end")
	g.hands[1] = [0,1,2,3,4,5,6,7,8,9,10,27,29]
	g.offered = 11
	check(g.bot_claim(1).get("kind") == "chow", "late in the hand allow an ordinary chow")

func _test_bot_fan_boundary() -> void:
	var g := Round.new()
	g.number = 1
	g.wildcard = 33
	g.wall = [19,7]
	g.turn = 3
	g.phase = Round.Phase.CLAIM
	g.offered = 26
	g.hands[0] = [9,10,11,26]
	g.melds[0] = [{"kind":"pung","tiles":[27,27,27]}, {"kind":"chow","tiles":[21,22,23]}, {"kind":"pung","tiles":[7,7,7]}]
	g.flowers[0] = [34,35]
	check(g._score(0,26).fan == 7 and g.claims(0).has({"kind":"win"}) and g.bot_claim(0).get("kind") != "win", "seven fan discard win is human-only")
	g.flowers[0].append(36)
	check(g._score(0,26).fan == 8 and g.bot_claim(0).get("kind") == "win","eight fan discard win accepted")
	g.turn = 0
	g.drawn = 26
	g.phase = Round.Phase.DISCARD
	g.hands[0].append(26)
	g.flowers[0].clear()
	var base: int = g._score(0).fan
	for i in range(7-base):
		g.flowers[0].append(34+i)
	check(g.can_self_win() and not g.can_self_win(Round.BOT_MIN_FAN),"seven fan self-draw is human-only")
	g.flowers[0].append(41)
	check(g.can_self_win(Round.BOT_MIN_FAN),"eight fan self-draw accepted")

func _test_kongs() -> void:
	var g := Round.new()
	g.phase = Round.Phase.DISCARD
	g.wall = [8,9]
	g.drawn = 4
	g.hands[0] = [4,4,4,4]
	check(g.declare_kong({"kind":"concealed","tile":4}), "concealed kong legal")
	check(g.hands[0] == [8] and g.wall == [9] and g.melds[0][0].tiles.size() == 4, "draw from tail once")
	g.hands[0] = [5]
	g.hands[1] = [5,5,5]
	g.discard(5)
	g.resolve({1:{"kind":"kong"}})
	check(g.drawn == 9 and g.turn == 1 and g.wall.is_empty() and g.hands[1] == [9], "exposed kong")
	g.hands[1] = [9,9,9,9]
	check(g.own_kongs().is_empty(), "no kong without supplement")
	for rob in [false,true]:
		g = Round.new()
		g.phase = Round.Phase.DISCARD
		g.wall = [21,22]
		g.hands[0] = [2]
		g.drawn = 2
		g.melds[0] = [{"kind":"pung","tiles":[2,2,2]}]
		g.hands[1] = [0,1,9,10,11,18,19,20,27,27,27,31,31]
		g.declare_kong({"kind":"added","tile":2})
		check(g.rob_kong and g.claims(1) == [{"kind":"win"}], "only win may rob an added kong")
		g.resolve({1:{"kind":"win"}} if rob else {})
		if rob:
			check(g.winner == 1 and g.melds[0][0].tiles.size() == 3 and g.wall == [21,22], "robbed kong stays a pung")
		else:
			check(g.drawn == 21 and g.melds[0][0].tiles.size() == 4, "added kong after passes")

func _test_finish() -> void:
	var g := Round.new()
	g.phase = Round.Phase.DISCARD
	g.hands[0] = [0,1,2,9,10,11,18,19,20,27,27,27,31,31]
	g.drawn = 31
	check(g.self_win(), "self-draw win")
	var price: int = g.winning_score.fan + 8
	check(g.scores == [3*price,-price,-price,-price], "self-draw settlement")
	check(not g.self_win() and not g.discard(31), "closed hand cannot settle twice")
	g = Round.new()
	g.phase = Round.Phase.DISCARD
	g.hands[0] = [0]
	g.discard(0)
	g.resolve({})
	check(g.phase == Round.Phase.FINISHED and g.winner == -1 and g.scores == [0,0,0,0], "empty wall draw")
