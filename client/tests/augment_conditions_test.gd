extends "res://tests/fixtures/augment_cases.gd"

func _initialize() -> void:
	for bad in [{"fan_any":["平和","平和"]},{"fan_all":["假番"]},{"fan_any":[]},{"pair_count":8},{"draw_in":[0]},{"meld_in":["pung"]},{"flower_group":"plants"},{"seat_wind":4}]:
		reject([{"on":"on_win","action":"add_fan","value":2,"if":bad}])
	reject([{"on":"on_discard","action":"add_bonus","value":1,"if":{"fan_any":["平和"]}}])
	reject([{"on":"on_round_end","action":"clear_counter","name":"未建"}])
	var id := add_pack_card("divisions",[
		{"on":"on_win","action":"add_fan","value":100,"if":{"fan_any":["平和","一般高"]}},
		{"on":"on_win","action":"add_fan","value":3,"if":{"fan_all":["平和","清一色"]}},
		{"on":"on_win","action":"add_fan","value":5,"if":{"wildcards_lt":1,"closed":true,"seat_wind":0}},
	])
	var mul := add_pack_card("twice",[{"on":"on_win","action":"multiply_fan","value":2}])
	var g := with_cards([mul,id])
	g.wall = [2,3,4]
	g.wildcard = 33
	g.hands[0] = [0,0,1,1,2,2,3,3,4,4,5,5,6,6]
	g.drawn = 6
	var score := g._score(0,-1,Round.ScoreMode.OPTIONS)
	var title: String = Cards.CARDS[id].title
	check(score.details.get(title)==108 and score.details.has("平和"),"rerank divisions with included fans excluded "+str(score.details))
	check(score.fan==score.options[0].fan and score.fan==g._score(0).fan and not g._score(0).has("options"),"consistent maximum, no options in default result")
	var last := 100000
	for option in score.options:
		check(option.fan<=last and option.fan==option.details[Cards.CARDS[mul].title+" ×2"]*2,"ordered additive then multiply")
		last = option.fan
	check(score.options.any(func(o): return o.details.has("连七对") and o.details.get(title)==5),"alternate retains its own score")
	g.melds[0] = [{"kind":"concealed","tiles":[33,33,33,33]}]
	var fake := {"details":{},"patterns":[],"fan":6}
	Effects.score(g,0,fake,[3,4],3,true,12)
	check(Effects.closed(g,0) and not fake.details.has(title),"concealed kong stays closed and counts actual jokers")
	g.melds[0][0].kind = "added"
	check(not Effects.closed(g,0),"added kong is open")
	var events := add_pack_card("events",[
		{"on":"on_round_start","action":"add_counter","name":"落后","value":"higher_scores"},
		{"on":"on_round_end","action":"add_counter","name":"连败","value":1,"scope":"match","if":{"winner":false}},
		{"on":"on_round_end","action":"clear_counter","name":"连败","if":{"winner":true}},
		{"on":"on_table_flower","action":"add_bonus","value":3,"every":2,"limit":1,"if":{"flower_group":"plants"}},
		{"on":"on_other_meld","action":"add_bonus","value":2,"distinct":"source","if":{"meld_in":["chow","pung","kong"]}},
		{"on":"on_item","action":"add_bonus","value":4,"distinct":"item_card"},
		{"on":"on_discard","action":"add_bonus","value":5,"per_tile":true,"limit":1,"if":{"manual":true,"tile_kind":"wind"}},
		{"on":"on_win","action":"add_fan","value":8,"if":{"tier_count":1,"last_winner":true,"higher_scores":2,"source_dealer":true,"draw_lt":6}},
	])
	g = with_cards([events])
	g.scores = [1,1,3,4]
	g.start_hand()
	var p: Dictionary = g.powers[0]
	check(Effects.counter(p,events,"落后")==2,"ties not higher")
	var before: int = p.bonus
	for kind in ["added","concealed","kong","chow"]:
		Effects.others(g,1,"on_other_meld",{"meld_kind":kind})
	for i in [4,5,4]: Effects.emit(g,0,"on_item",{"tile":1,"item_card":i})
	p.listening = true
	Effects.discard(g,[27],false)
	check(p.bonus==before+10,"only exposed, distinct and manual")
	Effects.discard(g,[3,28],true)
	check(p.bonus==before+15,"both tiles inspected")
	Effects.finish(g)
	check(Effects.counter(p,events,"连败")==1,"draw counts as non-win")
	g.winner = 0
	Effects.finish(g)
	g.start_hand()
	check(Effects.counter(g.powers[0],events,"连败")==0 and g.previous_winner==0,"clear persistent counter and keep previous win")
	g.turn = g.dealer
	var cond: Dictionary = Cards.hooks(events,"on_win")[0]["if"]
	check(Effects.matches(g,0,cond,{"source":1},events) and not Effects.matches(g,0,cond,{"source":-1},events),"dealer discard only")
	var state := MatchState.new()
	state.game = g
	var copy := MatchState.new()
	check(copy.restore(state.save()) and copy.game.previous_winner==0,"saved last winner")
	var old: Array = Marshalls.base64_to_variant(state.save())
	old[0].erase("previous_winner")
	check(copy.restore(Marshalls.variant_to_base64(old)) and copy.game.previous_winner==-1,"unknown winner in older save")
	finish("Shared scoring and trigger predicates")
