extends "res://tests/fixtures/augment_cases.gd"

const Skill = Round.Technique
const FIVE = [0,1,2,6,7,8,12,14,19,20,21,27,27]
var weave: int
var chow: int
var guard: int
var riddle: int
var suit: int

func _initialize() -> void:
	var edit := {"on":"before_discard","action":"technique","kind":"river_complement","name":"补数"}
	var lead := {"on":"before_discard","action":"technique","kind":"show_chow","name":"约吃","draws":2,"value":5,"bonus_name":"成约"}
	var reserve := {"on":"before_discard","action":"technique","kind":"guard_face","name":"护牌","draws":1}
	var predict := {"on":"before_discard","action":"technique","kind":"predict_wait","name":"猜牌","value":9}
	var match_suit := {"on":"before_discard","action":"technique","kind":"predict_suit","name":"猜门","value":3,"bonus_name":"同门"}
	reject([match_suit.merged({"draws":1})])
	reject([match_suit.merged({"value":0},true)])
	reject([{"on":"before_discard","action":"technique","kind":"predict_suit","name":"缺番"}])
	for bad in [edit.merged({"draws":1}),edit.merged({"value":2}),edit.merged({"kind":"other"},true),
			lead.merged({"draws":0},true),lead.merged({"bonus_name":""},true),reserve.merged({"bonus_name":"坏"}),predict.merged({"value":true},true),
			predict.merged({"on":"on_listen"},true),reserve.merged({"draws":1.5},true),lead.merged({"if":{}})]:
		reject([bad])
	reject([edit,lead])
	reject([lead,{"on":"on_claim","action":"self_draw_only"}])
	weave = add_pack_card("thread",[edit])
	chow = add_pack_card("signal",[lead])
	guard = add_pack_card("shelter",[reserve])
	riddle = add_pack_card("guess",[predict])
	suit = add_pack_card("suit",[match_suit])
	_suit()
	check(not Cards.can_add([weave],riddle) and not Cards.can_add([chow],Cards.Id.SOLO),"single skill slot and claim requirement")
	_river()
	_chow()
	_guard()
	_wait()
	_interruptions()
	_automatic()
	finish("Shared technique pack, payment, protection and secrets")

func _game(ids: Array, hand: Array) -> Round:
	var g := with_cards(ids)
	g.start_hand()
	g.hands = [hand.duplicate(),[],[],[]]
	g.wildcard = 33
	g.drawn = hand.back()
	g.opening_draw = false
	g.meld_discard = false
	g.flowers = [[],[],[],[]]
	return g

func _river() -> void:
	var g := _game([weave],[0,1,2,3,4,5,12,13,21,23,26,30,31,31])
	g.drawn = 30
	g.rivers = [[4],[13],[13],[]]
	var hand: Array = g.hands[0].duplicate()
	var state := g.rng.state
	var data := Skill.context(g,0)
	check(data.targets==[22] and data.groups[0].choices.has([10,22]),"deduplicate third suit")
	check(not Skill.act(g,0,10,13,[]) and not Skill.act(g,1,10,22,[]),"invalid suit and actor rejected")
	for joker in [4,13,22,26]:
		g.wildcard = joker
		check(not Skill.act(g,0,10,22,[]),"no wildcard as pattern, source or target")
	g.wildcard = 33
	g.locked_tiles = [26]
	check(not Skill.act(g,0,10,22,[]),"locked tile")
	g.locked_tiles = []
	g.melds[0] = [{"kind":"kong","tiles":[22,22,22,22]}]
	check(not Skill.act(g,0,10,22,[]),"avoid fifth")
	g.melds[0] = []
	g.rivers[0].append(27)
	check(not Skill.act(g,0,10,22,[]),"no skipping river end")
	g.rivers[0].pop_back()
	check(g.hands[0]==hand and g.rng.state==state and not g.powers[0].has("technique"),"failed actions are pure")
	g.bench = [26,-1]
	check(Skill.act(g,0,10,22,[]) and g.bench[0]==22 and g.hands[0].has(22) and g.rivers[1]==[13],"bench and rivers")
	check(not Skill.act(g,0,10,22,[]) and g.discard(30) and _wait_faces(g)==[11,14,33],"one use and resulting waits")
	g.start_hand()
	check(not g.powers[0].has("technique"),"reset at hand start")
	g = _game([weave,Cards.Id.HEROIC],[0,1,2,3,4,5,12,13,14,21,23,26,30,31,31])
	g.double_draws = [26,30]
	g.drawn = 30
	g.rivers = [[4],[13],[],[]]
	check(Skill.act(g,0,11,22,[]) and g.double_draws==[22,30] and g.can_self_win(),"changed pickup can self win")

func _wait_faces(g: Round) -> Array:
	return Round.Scoring.wait_patterns(g.hands[0],[],g.wildcard,0,0).keys()

func _chow() -> void:
	var g := _game([chow,Cards.Id.REACH_ACROSS,Cards.Id.GLUTTON],[11,12,14,17])
	check(not Skill.act(g,0,11,12,[11]),"cannot discard displayed copies")
	check(Skill.act(g,0,11,12,[17]),"announce chow")
	g.turn = 2
	g.offered = 13
	g.rivers[2] = [13]
	check(g.claims(0).has({"kind":"chow","first":11}),"matched across")
	g.resolve({0:{"kind":"chow","first":11}})
	check(Skill.bonus(g,0,13)==5 and Effects.bonus_for(g.powers[0],Cards.Id.GLUTTON)==5,"exact match plus normal on_chow once")
	check(Effects.spent(g.powers[0],Cards.Id.REACH_ACROSS,Cards.trait_for(Cards.Id.REACH_ACROSS,"chow_from"))==0,"save cross-seat charge")
	g = _game([chow],[11,12,14,17])
	Skill.act(g,0,11,12,[17])
	g.turn = 2
	g.offered = 13
	g.rivers[2] = [13]
	g.hands[1] = [13,13,8]
	check(g.claims(0)==[{"kind":"chow","first":11}],"only marked pair acquires permission")
	g.resolve({0:{"kind":"chow","first":11},1:{"kind":"pung"}})
	check(g.turn==1 and Skill.bonus(g,0,13)==0 and Skill.status(g,0,1).draws==2,"pung wins, keeps interval")
	g._draw(0,true)
	check(Skill.status(g,0,1).draws==2,"supplement doesn't count")
	g._draw(0)
	check(Skill.status(g,0,1).draws==1,"one normal draw")
	g._draw(0)
	check(Skill.status(g,0,1).faces.is_empty(),"second draw expires")

func _guard() -> void:
	var g := _game([guard],[13,20,23])
	check(Skill.act(g,0,13,-1,[23]),"arm")
	g.hands[1] = FIVE.duplicate()
	g.phase = Round.Phase.DISCARD
	check(g.discard(13) and g.claims(1).has({"kind":"win"}),"no immediate protection")
	g = _game([guard,Cards.Id.EMPTY_CITY],[13,20,23])
	Skill.act(g,0,13,-1,[23])
	g._draw(0)
	g.hands[1] = FIVE.duplicate()
	g.hands[2] = [13,13,6]
	check(not Decisions.act(g,0,"guard",0,-1,[13]),"no simultaneous full guard")
	check(g.discard(13) and g.claims(1).has({"kind":"chow","first":12}) and not g.claims(1).has({"kind":"win"}),"no win, chow intact")
	g.resolve({1:{"kind":"win"},2:{"kind":"pung"}})
	check(g.turn==2 and g.winner==-1,"forced win rejected, pung allowed")
	g = _game([guard,Cards.Id.HEROIC],[13,13,20,21,23])
	g.double_draws = [21,23]
	Skill.act(g,0,13,-1,[21,23])
	g._draw(0)
	g.hands[1] = FIVE.duplicate()
	check(g.discard_pair([13,13]) and g.claims(1).has({"kind":"win","tile":13}),"second equal copy still claimable")
	g = _game([guard],[13,20,23])
	Skill.act(g,0,13,-1,[23])
	g._replace_hand_tile(0,0,17)
	g._replace_hand_tile(0,0,13)
	g._draw(0)
	check(Skill.protected_face(g,0)==-1,"losing last copy cancels permanently")

func _wait() -> void:
	var g := _game([riddle,Cards.Id.ASCENSION,Cards.Id.RECONSIDER],FIVE+[30])
	g.wall = [8,9,10,11]
	var state := MatchState.new()
	state.stage = "play"
	state.game = g
	check(not Skill.act(g,0,17,13,[30]) and not Skill.act(g,0,13,1,[30]) and not Skill.act(g,0,33,13,[30]),"fake, wrong suit and joker disallowed")
	check(state.move(0,JSON.parse_string('{"op":"technique","value":13,"extra":10,"tiles":[30]}')),"announce listen through JSON")
	check(Skill.status(g,0,0).truth==13 and Skill.status(g,0,1).faces==[10,13] and not Skill.status(g,0,1).has("truth"),"private truth, sorted public pair")
	g.turn = 1
	g.offered = 13
	var saved := state.save()
	var restored := MatchState.new()
	check(restored.restore(saved) and restored.game.powers[0].technique.truth==13,"restore private stake")
	var score := g._score(0,13)
	check(score.details.get("猜牌")==9 and score.fan==(4+9+6)*2,"base, skill, card, then multiply")
	check(not g._score(0,33).details.has("猜牌") and state.save()==saved,"physical win only and scoring pure")
	g._draw(0)
	check(Decisions.act(g,0,"withdraw") and not Skill.status(g,0,1).faces.size() and Skill.context(g,0).is_empty(),"withdraw loses reward and no refund")

func _interruptions() -> void:
	var g := _game([chow],[11,12,18,29])
	g.locked_tiles = [12]
	check(not Skill.act(g,0,11,12,[29]),"marked pair cannot include a lock")
	g.locked_tiles = []
	g.wildcard = 11
	check(not Skill.act(g,0,11,12,[29]),"marked pair cannot include the joker")
	g.wildcard = 33
	check(Skill.act(g,0,11,12,[29]),"mark valid pair")
	g.turn = 3
	g.rivers[3] = [13]
	g.offered = 13
	g.resolve({0:{"kind":"chow","first":11}})
	check(Skill.bonus(g,0,13)==5 and g.melds[0].size()==1,"ordinary upstream chow earns the reward")
	g = _game([chow],[11,12,14,29])
	Skill.act(g,0,11,12,[29])
	g._replace_hand_tile(0,0,17)
	g._replace_hand_tile(0,0,11)
	check(not Skill.matches_chow(g,0,13,11),"lost pair cannot be restored")
	for key in ["lock_until","listening","dance_finished"]:
		g = _game([chow],[11,12,14,29])
		Skill.act(g,0,11,12,[29])
		g.powers[0][key] = 3 if key=="lock_until" else true
		Skill.refresh(g,0)
		check(Skill.status(g,0,0).faces.is_empty(),"show ends on "+key)
	for card in [guard,chow]:
		g = _game([card],[11,12,14,29])
		g.powers[0].dance_finished = true
		check(Skill.context(g,0).groups.is_empty(),"no new mark after final exchange")
		g.powers[0].dance_finished = false
		g.wall = []
		check(Skill.context(g,0).groups.is_empty(),"no mark with empty wall")
	g = _game([weave],[0,1,2,3,4,5,12,13,14,21,23,26,31,31])
	g.rivers = [[4],[13],[],[]]
	g.drawn = -1
	g.meld_discard = true
	check(Skill.act(g,0,11,22,[]) and not g.can_self_win(),"editing after claim still requires a discard")

func _suit() -> void:
	var g := _game([suit],FIVE+[17])
	g.wildcard = 8
	g.locked_tiles = [6]
	for bad in [[0,-1,17],[4,-1,17],[1,1,17],[1,-1,8],[1,-1,27],[1,-1,6]]:
		check(not Skill.act(g,0,bad[0],bad[1],[bad[2]]),"reject self, missing seat, extra option and illegal faces")
	var state := MatchState.new()
	state.game = g
	state.stage = "play"
	g.hands[1] = [17,17,13]
	check(state.move(0,JSON.parse_string('{"op":"technique","value":1,"tiles":[17]}')),"public target via JSON")
	for viewer in 4:
		var info := Skill.status(g,0,viewer)
		check(info.suit==1 and info.target==1 and info.faces.is_empty(),"only public target and suit")
	var resumed := MatchState.new()
	check(resumed.restore(state.save()),"resume pending prediction")
	g = resumed.game
	g.resolve({1:{"kind":"pung"}})
	check(g.turn==1 and g.discard(13) and Skill.bonus(g,0,13)==3,"discard after claiming the marked tile counts")
	check(not Skill.status(g,0,1).has("target") and g.claims(0).has({"kind":"win"}),"resolve before claims")
	g.resolve({0:{"kind":"win"}})
	check(g.winner==0 and g.winning_score.details.get("同门")==3,"pay the pack's configured value exactly once")
	g.start_hand()
	check(not g.powers[0].has("technique"),"no carry")
	for faces in [[27,11],[4,13],[13,4]]:
		g = _game([suit,Cards.Id.HEROIC],[11,29,3,4,5])
		g.double_draws = [11,29]
		check(not Skill.act(g,0,2,-1,[29,11]) and Skill.act(g,0,2,-1,[11,29]),"only first face must be a natural number")
		g._draw(1)
		check(g.discard(g.drawn) and Skill.status(g,0,1).has("target"),"other seat cannot settle")
		g._draw(2)
		g.hands[2] = faces.duplicate()
		g.double_draws = faces.duplicate()
		g.wildcard = 13
		g.powers[2].listening = true
		check(g.discard_pickup(),"automatic paired discard")
		var reward := 3 if faces[0]==13 else 0
		check(Skill.bonus(g,0,0)==reward and not Skill.status(g,0,2).has("target"),"first printed suit only, including printed joker")
		Skill.resolve_discard(g,2,11)
		check(Skill.bonus(g,0,0)==reward,"later discards cannot change the outcome")

func _automatic() -> void:
	var g := _game([guard],[13,20,29])
	g.wall = [6,7,8,13]
	Skill.act(g,0,13,-1,[29])
	g.powers[0].listening = true
	g.hands[1] = FIVE.duplicate()
	g._draw(0)
	check(g.drawn==13 and g.discard_pickup() and not g.claims(1).has({"kind":"win"}),"automatic discard protected")
	g.powers[0].listening = false
	g._draw(0)
	check(g.discard(13) and g.claims(1).has({"kind":"win"}),"protection is not permanent")
	g = _game([guard,Cards.Id.HEROIC],[13,20,21,22,29])
	g.double_draws = [22,29]
	Skill.act(g,0,13,-1,[22,29])
	g._draw(0)
	g.hands[1] = FIVE.duplicate()
	g.hands[2] = [0,1,2,6,7,8,12,13,14,19,21,27,27]
	check(g.discard_pair([20,13]) and g.claims(2).has({"kind":"win","tile":20}) and not g.claims(1).has({"kind":"win","tile":13}),"only the matching second face is covered")
	for method in ["self","rob"]:
		g = _game([riddle],FIVE+[29])
		g.wall = [8,9,10,13]
		check(Skill.act(g,0,13,17,[29]),"announce a fresh riddle")
		if method=="self":
			g._draw(0)
			check(g.self_win(),"self draw")
		else:
			g.hands[1] = [13]
			g.turn = 1
			g.offered = 13
			g.rob_kong = true
			g.resolve({0:{"kind":"win"}})
		check(g.winner==0 and g.winning_score.details.get("猜牌")==9,"reward physical tile on "+method)
