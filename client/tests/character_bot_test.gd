extends "res://tests/fixtures/augment_cases.gd"

const Bot = preload("res://game/augments/decision_bot.gd")
const Plans = preload("res://game/augments/technique_bot.gd")
const GAP := [0,1,2,3,4,5,12,13,21,23,26,30,31,31]
const OPEN := [0,1,2,3,4,5,12,13,21,22,23,30,31,31]
const CHOW := [0,1,2,6,7,8,11,12,18,19,23,28,31,31]
const WAIT := [0,1,2,6,7,8,12,14,19,20,21,27,27,30]

func _initialize() -> void:
	for seat in 4:
		_choices(seat)
		_visible(seat)
	_standings()
	_draft()
	finish("Character bot tactics across seats and final-hand standings")

func _game(seat: int, id: int, tiles: Array) -> Round:
	var g := Round.new()
	g.rng.seed = 217
	g.start_hand()
	for offset in 4:
		g.characters[(seat+offset)%4] = 1+(id-1+offset)%Round.Characters.ROSTER.size()
	g.turn = seat
	g.wildcard = 33
	g.opening_draw = false
	g.hands[seat] = tiles.duplicate()
	g.drawn = 30 if tiles.has(30) else 28
	g.powers[seat].active_draws = 1
	return g

func _decision(g: Round) -> Dictionary:
	return Bot.discard(g,g.turn,g.bot_discard())

func _choices(seat: int) -> void:
	var next := (seat+1)%4
	var g := _game(seat,1,GAP)
	g.rivers[seat] = [4]
	g.rivers[next] = [13]
	var cmd := _decision(g)
	check(cmd.op=="technique" and cmd.extra==22 and g.hands[seat][cmd.value]==26,"weave a two-sided wait")
	g = _game(seat,1,OPEN)
	g.rivers[seat] = [4]
	g.rivers[next] = [13]
	check(not g.Technique.context(g,seat).groups.is_empty() and _decision(g).op!="technique","keep a complete run")
	g = _game(seat,2,CHOW)
	cmd = _decision(g)
	check(cmd.op=="technique" and g.Technique.act(g,seat,cmd.value,cmd.extra,cmd.tiles),"announce a useful chow")
	g = _game(seat,2,[0,0,1,1,4,4,11,11,12,12,22,22,28,30])
	check(_decision(g).op!="technique","do not open six pairs")
	g = _game(seat,3,CHOW)
	check(_decision(g).op!="technique","save protection early without a visible threat")
	g.powers[next].listening = true
	g.powers[next].technique = {"kind":"predict_wait","faces":[11,16],"truth":11}
	cmd = _decision(g)
	check(cmd.op=="technique" and cmd.value==11,"plan for a publicly announced face")
	g = _game(seat,4,WAIT)
	cmd = _decision(g)
	check(cmd.op=="technique" and cmd.value==13 and cmd.extra/9==1 and cmd.extra!=13,"predict an unseen true face")
	g = _game(seat,4,OPEN)
	g.scores[seat] = 55
	check(_decision(g).op=="listen","lead with a broad wait without revealing it")

	g = _game(seat,5,WAIT.slice(0,-1)+[17])
	g.drawn = 17
	g.rivers[next] = [1,6]
	g.rivers[(seat+2)%4] = [10,12]
	cmd = _decision(g)
	check(cmd.op=="technique" and cmd.value==(seat+2)%4 and cmd.tiles==[17],"predict a public discard pattern without breaking the wait")
	g.hands[next].fill(12)
	g.wall.reverse()
	check(cmd==_decision(g),"prediction ignores hidden hands and wall order")

func _visible(seat: int) -> void:
	var other := (seat+1)%4
	var g := _game(seat,3,CHOW)
	g.powers[other].listening = true
	g.powers[other].technique = {"kind":"predict_wait","faces":[11,16],"truth":11}
	var first := Plans.new(g,seat,{}).choose([28],false)
	g.hands[other] = [11,11,11,16,16,16,18,19,20,9,10,11,14]
	g.wall.reverse()
	g.powers[other].technique.truth = 16
	check(Plans.new(g,seat,{}).choose([28],false)==first,"hidden hand, wall order and secret do not affect the plan")
	g.wall = g.wall.slice(0,23)
	g.powers[other].erase("technique")
	g.powers[other].listening = false
	check(_decision(g).op=="technique","short wall changes protection timing")

func _standings() -> void:
	var g := _game(0,1,OPEN)
	g.hands[0].erase(30)
	g.flowers[0] = []
	g.phase = Round.Phase.CLAIM
	g.turn = 2
	g.number = 5
	g.offered = 11
	g.rivers[2] = [11]
	g.scores = [-8,33,-11,-14]
	check(g._score(0,11).fan==4 and g.bot_claim(0).get("kind")!="win","four fan leaves second place")
	g.offered = 14
	g.rivers[2] = [14]
	check(g._score(0,14).fan==11 and g.bot_claim(0).kind=="win","eleven fan wins match")
	g.scores = [3,39,-20,-22]
	check(not g.bot_accepts_win(0,2,4),"tied lead is insufficient")
	check(g.bot_accepts_win(0,1,4) and g.bot_accepts_win(0,-1,4),"simulate actual payer and self draw")
	g.scores = [20,0,-11,-9]
	check(g.bot_accepts_win(0,2,4),"keep a sole lead")
	g.number = 4
	check(not g.bot_accepts_win(0,2,4),"earlier hands still use the usual floor")
	g.powers[0].lock_until = g.powers[0].active_draws+1
	check(g.bot_accepts_win(0,-1,1),"locked self win is mandatory")

func _draft() -> void:
	var state := MatchState.new()
	state.game.characters = [1,2,3,4]
	var good := [Cards.Id.LANTERN_MARKET,Cards.Id.GLUTTON,Cards.Id.TEST_WATERS,Cards.Id.PROMISE]
	for seat in 4:
		state.offers.append([Cards.Id.COPY,good[seat],Cards.Id.HEROIC])
		check(state.bot_command(seat).value==good[seat],"prefer matching shared traits")
