extends "res://tests/fixtures/augment_cases.gd"

func _initialize() -> void:
	reject([{"on":"on_pung","action":"prepare","kind":"choose","repeat":2,"name":"重复"}])
	reject([{"on":"before_discard","action":"item","kind":"choice","modes":["to_suit"],"name":"缺","cooldown":1}])
	reject([{"on":"before_discard","action":"item","kind":"choice","modes":["wind"],"name":"缺","cooldown":1,"mode_cost":{"wind":{"钱":1}}}])
	reject([{"on":"before_discard","action":"item","kind":"choice","modes":["wind"],"name":"缺","cooldown":1,"mode_if":{"copy":{"dealer":true}}}])
	_modes()
	_followup()
	_pung()
	finish("Conditional modes, repeat and meld edit pipeline")

func _modes() -> void:
	var gift := add_pack_card("gift",[
		{"on":"on_discard_claimed","action":"add_counter","name":"下家","value":1,"limit":1,"if":{"source_offset":1}},
		{"on":"on_discard_claimed","action":"add_counter","name":"对家","value":1,"limit":1,"if":{"source_offset":2}},
		{"on":"before_discard","action":"item","kind":"choice","name":"礼","cooldown":1,
			"modes":["river_next","river_across","copy","wind"],"mode_cost":{"river_next":{"下家":1},"river_across":{"对家":1}},
			"mode_if":{"copy":{"seat_wind":2},"wind":{"seat_wind":1}}}
	])
	var control := add_pack_card("limits",[
		{"on":"on_opening","action":"pick","mode":"suit"},
		{"on":"before_discard","action":"item","kind":"choice","name":"转","cooldown":1,"unique_target":true,
			"modes":["orphan","make_pair","wind_dragon","to_suit"]}])
	var g := with_cards([gift,control])
	g.start_hand()
	Decisions.act(g,0,"choose_suit",2)
	g.wildcard = 33
	g.hands[0] = [0,0,1,2,3,4,5,9,10,16,27,28,31,32]
	g.powers[0].locked_tiles = [4]
	g.rivers = [[],[9,9,32,33],[28],[]]
	check(g.item_wait(0,gift)==-2,"no affordable mode")
	for seat in [1,1,2]:
		Effects.emit(g,0,"on_discard_claimed",{"tile":0,"source":seat})
	var data := Edits.normalize(JSON.parse_string(JSON.stringify(Edits.context(g,0,gift))))
	check(data.modes.size()==2 and Edits.targets(data,0,[2])==[[9],[32]] and Edits.targets(data,1,[2])==[[28]],"only authorized modes and current river")
	g.rivers[1].clear()
	check(not Edits.apply(g,0,gift,false,0,[2],0) and Effects.counter(g.powers[0],gift,"下家")==1,"stale river, no charge")
	check(Edits.apply(g,0,gift,false,1,[2],0) and Effects.counter(g.powers[0],gift,"下家")==1 and Effects.counter(g.powers[0],gift,"对家")==0 and g.rivers[2]==[28],"charge chosen mode only")
	data = Edits.normalize(JSON.parse_string(JSON.stringify(Edits.context(g,0,control))))
	check(not data.sources.has(data.hand.find(4)),"locked copies excluded")
	check(Edits.eligible(data,0)==[0,1,data.hand.find(28),data.hand.rfind(28)] and Edits.targets(data,0,[0])==[[8],[17],[18],[26],[29],[30]],"only missing orphans")
	check(not Edits.eligible(data,1).has(0) and Edits.targets(data,1,[2]).has([3]) and not Edits.targets(data,1,[2]).has([28]),"single to another single")
	check(Edits.targets(data,3,[2])==[[20]] and Edits.targets(data,3,[data.hand.find(27)]).is_empty(),"chosen suit only")
	check(Edits.apply(g,0,control,false,2,[data.hand.find(27)],0),"wind to dragon")
	g._set_item_wait(0,control,0)
	data = Edits.context(g,0,control)
	check(Edits.targets(data,2,[data.hand.find(28)])==[[32]],"wildcard and used target excluded")
	g._set_item_wait(0,gift,0)
	g.dealer = 2
	check(Edits.context(g,0,gift).modes.back().kind=="copy","seat condition")

func _followup() -> void:
	var id := add_pack_card("repeat",[
		{"on":"on_acquire","action":"add_counter","name":"印","value":1,"scope":"match"},
		{"on":"after_deal","action":"prepare","kind":"choose","name":"落印","repeat":2,"cost":{"印":1}}
	])
	var g := with_cards([id])
	g.start_hand()
	g.hands[0] = range(1,14)
	g.wildcard = 30
	check(Decisions.act(g,0,"prepare",0,0,[3]),"first edit")
	var state := MatchState.new()
	state.game = g
	var copy := MatchState.new()
	check(copy.restore(state.save()),"resume second edit")
	g = copy.game
	var data: Dictionary = Decisions.view(g,0).prepare
	check(data.remaining==1 and data.hand[0]==0 and not data.sources.has(0),"first target protected")
	check(not Decisions.act(g,0,"prepare",0,0,[0]) and Decisions.act(g,0,"prepare",0,0,[1]),"second distinct copy only")
	check(g.hands[0].size()==14 and g.hands[0].count(0)>=2 and Effects.counter(g.powers[0],id,"印")==0,"pay once and draw once")
	g.start_hand()
	check(g.phase==Round.Phase.DISCARD,"one match charge")

func _pung() -> void:
	var first := add_pack_card("first",[{"on":"on_pung","action":"prepare","name":"凑对","kind":"make_pair","limit":2}])
	var second := add_pack_card("second",[{"on":"on_pung","action":"prepare","name":"成刻","kind":"make_pung","every":2,"limit":1}])
	var g := with_cards([Cards.Id.WORTH_WAITING,first,second])
	g.start_hand()
	g.wildcard = 30
	g.hands[0] = [0,0,1,1,2,2,4,5,6,7,8,9,10]
	var size := g.wall.size()
	for j in 3:
		g.turn = 3
		g.phase = Round.Phase.CLAIM
		g.offered = j
		g.rivers[3].append(j)
		g.resolve({0:{"kind":"pung"}})
		if j==0:
			check(g.phase==Round.Phase.PREPARE and g.effect_card==first and Decisions.view(g,0).prepare.pung,"pung before convert")
			check(Decisions.act(g,0,"prepare",0,0,[4]) and g.phase==Round.Phase.CONVERT,"convert next")
			check(g.convert_to_wildcard(10) and g.discard(9),"normal discard follows")
		if j==1:
			check(Decisions.act(g,0,"skip_prepare") and g.effect_card==second and g.phase==Round.Phase.PREPARE,"second offer follows skip")
			var state := MatchState.new()
			state.game = g
			var copy := MatchState.new()
			check(copy.restore(state.save()),"restore second meld")
			g = copy.game
			var data: Dictionary = Decisions.view(g,0).prepare
			var idx: int = data.hand.find(6)
			check(Edits.targets(data,0,[idx]).has([5]) and Decisions.act(g,0,"prepare",0,1,[idx]),"pair into pung")
			check(g.phase==Round.Phase.DISCARD and g.hands[0].count(5)==3 and g.discard(8),"no extra pickup")
		if j==2:
			check(g.phase==Round.Phase.DISCARD and g.wall.size()==size and g.hands[0].size()==5,"pung limits apply after skips")
