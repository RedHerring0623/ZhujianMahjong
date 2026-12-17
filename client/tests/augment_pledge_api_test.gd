extends "res://tests/fixtures/augment_cases.gd"

const WAIT := [0,1,2,9,10,11,18,19,20,31,31,31,27]

func _initialize() -> void:
	reject([{"on":"on_win","action":"add_fan","value":1,"if":{"accepted":true}}])
	reject([{"on":"on_opening","action":"give_set","count":3,"if":{"accepted":true}},{"on":"after_deal","action":"pledge","name":"约"}])
	_natural()
	_deadline()
	_dynamic()
	_routes()
	finish("Natural-only scoring, decision timing and dynamic claims")

func _natural() -> void:
	var id := add_pack_card("natural",[
		{"on":"after_deal","action":"pledge","name":"封印"},
		{"on":"on_claim","action":"seal_wildcard","if":{"accepted":true}},
		{"on":"on_win","action":"add_fan","value":8,"if":{"accepted":true,"wildcards_gte":1}}
	])
	var s := MatchState.new()
	s.game.augment_pools[0] = [id,Cards.Id.COMEBACK]
	s.game.powers[0].augment = id
	s.game.rng.seed = 321
	s._start_hand()
	check(s.game.phase==Round.Phase.PREPARE and s.move(0,{"op":"skip_prepare"}),"prepare precedes pledge")
	check(s.view(0).pledge and not s.view(1).has("pledge") and s.game.hands[0].size()==13,"private choice before first pickup")
	var copy := MatchState.new()
	check(copy.restore(s.save()),"restore undecided")
	check(not s.move(1,{"op":"pledge","value":1}) and not s.move(0,{"op":"pledge","value":2}),"validate owner and choice")
	check(s.move(0,JSON.parse_string(JSON.stringify({"op":"pledge","card":id,"value":1}))) and copy.move(0,{"op":"pledge","value":0}),"accept and decline")
	var g := s.game
	check(g.hands[0].size()==14 and not s.move(0,{"op":"pledge","value":0}),"cannot undo")
	check(s.view(0).scoring_joker==-1 and s.view(1).scoring_joker==g.wildcard and copy.view(0).scoring_joker==g.wildcard,"owner only")
	g.wildcard = 33
	g.hands[0] = WAIT.duplicate()
	g.hands[0].append(33)
	g.drawn = 33
	check(not g.can_self_win() and g.wildcard_win_options(0).is_empty(),"joker cannot finish missing pair")
	g.hands[1] = g.hands[0].duplicate()
	check(not g._score(1).is_empty(),"opponent uses the joker")
	g.hands[1] = []
	g.hands[0].erase(33)
	g.phase = Round.Phase.CLAIM
	g.turn = 1
	g.offered = 33
	check(g.claims(0).is_empty() and not Effects.dangerous(g,1,33) and Effects.dangerous(g,1,27),"claims and risk agree")
	g.phase = Round.Phase.DISCARD
	g.turn = 0
	g.wildcard = 27
	g.drawn = 27
	g.hands[0].append(27)
	check(g.can_self_win() and g._score(0).details.get(Cards.CARDS[id].title)==8 and g.wildcard_win_options(0).is_empty(),"physical printed faces score without replacement")
	var after := MatchState.new()
	check(after.restore(s.save()) and after.game.scoring_wildcard(0)==-1,"sealed after restore")
	g.start_hand()
	check(g.scoring_wildcard(0)==g.wildcard,"fresh choice each hand")

func _deadline() -> void:
	var id := add_pack_card("clock",[
		{"on":"after_deal","action":"pledge","name":"立约"},
		{"on":"on_claim","action":"deny_win","if":{"accepted":true,"passed_draw_gte":8}},
		{"on":"on_win","action":"add_fan","value":22,"if":{"accepted":true,"passed_draw_lt":8}},
		{"on":"on_win","action":"add_fan","value":7,"if":{"accepted":true,"passed_draw_gte":8,"self_draw":true}}
	])
	check(not Cards.can_add([id],Cards.Id.LAST_DANCE),"no stalled draw conflict")
	var g := with_cards([id])
	g.start_hand()
	check(Decisions.act(g,0,"pledge",1),"accept deadline")
	g.wildcard = 32
	g.hands[0] = WAIT.duplicate()
	g.powers[0].active_draws = 7
	g.wall = [27,25,27]
	g._draw(0)
	var title: String = Cards.CARDS[id].title
	check(g._score(0).details.get(title)==22 and g.active_draws==8,"eighth pickup valid")
	check(Decisions.view(g,0).claim_notice.contains("本次出牌后") and not Decisions.view(g,1).has("claim_notice"),"owner-only advance warning")
	check(Effects.progress(g,0)[str(id)].contains("8 / 8") and g.may_claim_win(0),"forecast does not consume the window")
	g.discard(27)
	g.turn = 1
	g.offered = 27
	check(g._score(0,27).is_empty() and not g.may_claim_win(0),"deadline follows discard")
	check(Effects.progress(g,0)[str(id)].ends_with("不能点胡或抢杠胡"),"deadline progress after discard")
	g.offered = 31
	check(g.claims(0).has({"kind":"pung"}),"other claims still allowed")
	g._draw(0,true)
	check(g.active_draws==8 and g._score(0).details.get(title)==7,"supplement after deadline")

func _dynamic() -> void:
	var id := add_pack_card("switch",[
		{"on":"before_discard","action":"item","name":"改","kind":"choice","cooldown":1,"modes":["choose"],"limit":1,"warning":"此后仅能自摸","if":{"wall_lt":25}},
		{"on":"on_item","action":"add_counter","name":"用","value":1,"if":{"own_item":true}},
		{"on":"on_claim","action":"self_draw_only","if":{"counter_gte":{"用":1}}}
	])
	var g := with_cards([id])
	g.start_hand()
	g.hands[0] = range(14)
	g.wildcard = 33
	g.wall.resize(25)
	check(not g.claims_blocked(0) and not Edits.apply(g,0,id,false,0,[2],0),"wall boundary")
	g.wall.resize(24)
	check(Edits.apply(g,0,id,false,0,[2],0) and g.claims_blocked(0),"restriction only after use")
	check(Decisions.view(g,0).claim_notice.contains("仅可自摸"),"dynamic claim restriction shown after use")
	g.hands[0] = WAIT.duplicate()
	g.turn = 1
	g.offered = 31
	g.phase = Round.Phase.CLAIM
	check(g.claims(0).is_empty() and not Effects.dangerous(g,1,27),"block meld and win")
	g.resolve({0:{"kind":"pung"}})
	check(g.melds[0].is_empty(),"forged claim rejected")

func _routes() -> void:
	var stock := PackedInt32Array()
	var fixed := PackedInt32Array()
	stock.resize(34)
	stock.fill(1)
	fixed.resize(34)
	var routes := McrCalculator.discard_routes(Round.Tiles.counts(WAIT+[33]),stock,fixed,-1,0,false)
	check(routes.has(33) and routes[33][0]==1 and routes[33][1] & (1<<27) and not routes[33][1] & (1<<33),"natural discard routes")
	var classes := McrCalculator.guided_pools(Round.Tiles.counts(WAIT),stock,fixed,-1,0,false)
	check(classes.size()==34 and (classes[27]&7)==3 and (classes[33]&7)!=3,"natural guided pools")
	check(McrCalculator.guided_pools(Round.Tiles.counts(WAIT),stock,fixed,-2,0,false).is_empty(),"invalid sentinel")
