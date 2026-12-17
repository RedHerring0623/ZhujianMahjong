extends "res://tests/fixtures/augment_cases.gd"

func _initialize() -> void:
	reject([{"on":"on_opening","action":"pick","mode":"season","ranks":[1]}])
	reject([{"on":"on_opening","action":"pick","mode":"suit","ranks":[1,1]}])
	reject([{"on":"on_win","action":"add_fan","value":5,"if":{"chosen_flush":true}}])
	reject([{"on":"after_deal","action":"reforge","count":8}])
	var suit := add_pack_card("ranks",[
		{"on":"on_opening","action":"pick","mode":"suit","ranks":[1,4,7]},
		{"on":"on_chow","action":"add_bonus","value":2,"if":{"chosen_suit":true}},
		{"on":"on_win","action":"add_fan","value":5,"if":{"chosen_flush":true}},
	])
	var season := add_pack_card("seasons",[
		{"on":"on_opening","action":"pick","mode":"season"},
		{"on":"on_table_flower","action":"add_bonus","value":5,"if":{"chosen_flower":true}},
		{"on":"on_flower","action":"add_bonus","value":2,"if":{"chosen_flower":true}},
	])
	var g := with_cards([suit,season,Cards.Id.SWAP_CHARACTERS])
	g.start_hand()
	check(g.phase==Round.Phase.SUIT and Decisions.view(g,0).suits==[1,2] and g.hands[0].is_empty() and Decisions.view(g,1).is_empty(),"owner selects before deal")
	check(not Decisions.act(g,0,"choose_suit",0) and Decisions.act(g,0,"choose_suit",2),"deleted suit rejected")
	check(Decisions.view(g,0).suits==[34,35,36,37] and not Decisions.act(g,0,"choose_suit",38),"season range")
	g.wall.erase(36)
	g.wall.push_back(36) # seat 1 has no gifts, so takes the first physical draw
	var state := MatchState.new()
	state.game = g
	var copy := MatchState.new()
	check(copy.restore(state.save()),"restore mid-choice")
	g = copy.game
	check(Decisions.act(g,0,"choose_suit",36),"accept before flower")
	check(g.powers[0].picks[suit]==2 and g.powers[0].picks[season]==36,"independent picks")
	check(g.hands[0].size()==14 and g._contains_tiles(g.hands[0],[18,21,24]),"gift ranks")
	check(g.flowers[1].has(36) and g.powers[0].bonus==5,"opening flowers at other seat")
	Effects.emit(g,0,"on_chow",{"tile":4})
	Effects.emit(g,0,"on_chow",{"tile":19})
	check(g.powers[0].bonus==7,"chosen-suit chow only")
	g.wildcard = 1
	check(Effects._flush(g,0,[1,18,27],{"substitutions":[21]})==2 and Effects._flush(g,0,[1,18,27],{"substitutions":[11]})==-1,"substituted suit")
	var wind := add_pack_card("winds",[
		{"on":"on_opening","action":"give_tiles","tiles":["seat_wind","seat_wind"]},
		{"on":"after_deal","action":"reforge","count":3,"if":{"dealer":true}},
		{"on":"on_claim","action":"chow_from","from":"dealer","limit":2},
	])
	g = with_cards([wind])
	g.start_hand()
	check(g.phase==Round.Phase.REFORGE and Decisions.view(g,0).reforge_limit==3 and g.hands[0].count(27)>=2,"east gift and limit")
	check(not g.reforge(g.hands[0].slice(0,4)) and g.reforge([]),"reject over cap")
	g.turn = 1
	check(not g.Actions.may_chow(g,0),"dealer may not chow from next")
	g.turn = 2
	check(g.Actions.may_chow(g,0),"dealer may chow across")
	g.start_hand()
	check(g.phase==Round.Phase.DISCARD and g.hands[0].count(30)>=2,"nondealer gift")
	for i in 2:
		check(g.Actions.may_chow(g,0),"may chow dealer")
		Effects.meld(g,0,{"kind":"chow","tiles":[1,2,3]})
	check(not g.Actions.may_chow(g,0),"uses exhausted")
	g.turn = 3
	check(g.Actions.may_chow(g,0),"upstream still free")
	var keep := add_pack_card("keep",[{"on":"on_draft","action":"preserve_suits"},{"on":"on_win","action":"add_fan","value":4}])
	check(not Cards.can_add([keep],Cards.Id.SWAP_BAMBOO) and not Cards.can_add([Cards.Id.SWAP_DOTS],keep),"symmetric suit conflict")
	var look := add_pack_card("top",[
		{"on":"before_draw","action":"reorder","count":2,"take_first":true,"if":{"closed":true,"draw_in":[4,8]}},
	])
	var fixed := {"on":"before_draw","action":"reorder","count":2,"take_first":true,"if":{"draw_in":[4,8]}}
	reject([fixed,{"on":"before_draw","action":"majority_draw","draws":4}])
	reject([fixed,{"on":"before_draw","action":"final_exchange","draw":7,"count":10}])
	for other in [Cards.Id.GROWTH,Cards.Id.LAST_DANCE]:
		check(not Cards.can_add([look],other) and not Cards.can_add([other],look),"conflicting guaranteed draws")
	var early := add_pack_card("early",[{"on":"before_draw","action":"majority_draw","draws":3}])
	check(Cards.can_add([look],early) and Cards.can_add([early],look),"disjoint draw windows remain compatible")
	g = with_cards([look,Cards.Id.GUIDED_DRAW])
	g.start_hand()
	check(g.phase==Round.Phase.DISCARD,"not every draw")
	g.wall = [5,6,7,8,9]
	g.powers[0].active_draws = 3
	g._draw(0)
	check(g.wall_preview()==[9,8] and g.confirm_stargaze([1,0]) and g.drawn==8 and g.wall.back()==9,"chosen top precedes guidance")
	g.powers[0].active_draws = 7
	g.powers[0].listening = true
	g._draw(0)
	check(g.phase==Round.Phase.DISCARD,"listen bypasses reorder")
	for scenario in [
		[[4,5,6,7,8],[7,6],[4,5,8],[]],
		[[4,5,6,34,8],[4,6],[5,8],[34]],
		[[4,5,34,7,8],[7,4],[5,8],[34]],
		[[7,8],[7,8],[],[]],
	]:
		g = with_cards([look,Cards.Id.HEROIC,Cards.Id.GUIDED_DRAW])
		g.start_hand()
		g.wall = scenario[0]
		g.active_draws = 3
		g._draw(0)
		g.flowers[0] = []
		check(g.confirm_stargaze([1,0]) and g.double_draws==scenario[1] and g.wall==scenario[2] and g.flowers[0]==scenario[3],"keep the unchosen tile above the second draw")
	finish("Pre-deal actions, claims and conditional draws")
