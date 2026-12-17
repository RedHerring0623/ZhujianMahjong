extends "res://tests/fixtures/augment_cases.gd"

func _initialize() -> void:
	reject([{"on":"before_discard","action":"inspect","name":"缺"}])
	reject([{"on":"on_item","action":"reduce_wait","value":2,"target":"others"}])
	reject([{"on":"before_discard","action":"item","kind":"choice","name":"缺","cooldown":1,"replay":true,"modes":["within"]}])
	reject([{"on":"before_discard","action":"item","kind":"choice","name":"缺","cooldown":1,"modes":["probed_resuit"]}])
	_probe()
	_cooldowns()
	_cooldown_cycle()
	_repeat()
	finish("Charged inspection, cooldown and replay isolation")

func _probe() -> void:
	var id := add_pack_card("inspect",[
		{"on":"on_other_listen","action":"add_counter","name":"签","value":1,"distinct":"source"},
		{"on":"before_discard","action":"inspect","name":"签"},
		{"on":"before_discard","action":"item","kind":"choice","name":"转","modes":["probed_resuit"],"limit":1,"cooldown":1}
	])
	var g := with_cards([id])
	g.start_hand()
	g.wildcard = 33
	g.hands = [[0,2,6,8,10,13,15,18,20,21,23,24,25,27],[0,0,1,1,2,2,9,9,13,13,18,18,27],[],[]]
	check(not Decisions.risk(g,0).warning and not Decisions.act(g,0,"probe",27,-1,[],id),"no free information")
	for seat in [1,1,2]: Effects.others(g,seat,"on_other_listen")
	check(Decisions.risk(g,0).charges==2 and not Decisions.act(g,0,"probe",32,-1,[],id),"earn once per opponent, real tile only")
	g.hands[1][-1] = 6
	g.hands[1].sort()
	check(Decisions.act(g,0,"probe",6,-1,[],id) and not Decisions.act(g,0,"probe",6,-1,[],id),"one charge per face")
	check(Decisions.risk(g,0).danger==[6] and Decisions.view(g,1).is_empty(),"only checked face to owner")
	g.augment_pools[0].append(Cards.Id.TEST_WATERS)
	check(Decisions.act(g,0,"probe",27) and Decisions.risk(g,0).remaining==1 and Decisions.risk(g,0).charges==1,"independent probe pools")
	var state := MatchState.new()
	state.game = g
	var copy := MatchState.new()
	check(copy.restore(state.save()),"save checked tile")
	g = copy.game
	var data := Edits.normalize(JSON.parse_string(JSON.stringify(Edits.context(g,0,id))))
	check(Edits.eligible(data,0)==[2] and Edits.targets(data,0,[2])==[[15],[24]],"only paid dangerous tile")
	check(not Edits.apply(g,0,id,false,0,[1],0) and Edits.apply(g,0,id,false,0,[2],1) and g.item_wait(0,id)==-1,"one conversion")
	check(g.discard(0) and g.powers[0].inspected.is_empty() and Effects.counter(g.powers[0],id,"签")==1,"unspent stored, inspections cleared")

func _cooldowns() -> void:
	var id := add_pack_card("wait",[
		{"on":"before_discard","action":"item","kind":"choice","name":"转","modes":["resuit"],"cooldown":6},
		{"on":"on_item","action":"reduce_wait","target":"self","value":2},
		{"on":"on_item","action":"reduce_wait","target":"others","value":1}])
	var g := with_cards([id,Cards.Id.COPY,Cards.Id.ONE_STEP])
	g.start_hand()
	g.hands[0] = range(14)
	g.wildcard = 33
	check(g.use_item(0,1,Cards.Id.COPY) and g.item_wait(0,Cards.Id.COPY)==6,"legacy item")
	check(Edits.apply(g,0,id,false,0,[2],0) and g.item_wait(0,id)==6 and g.item_wait(0,Cards.Id.COPY)==5,"other waits only")
	check(Edits.apply(g,0,Cards.Id.ONE_STEP,false,0,[2],0) and g.item_wait(0,id)==4 and g.item_wait(0,Cards.Id.COPY)==5,"no chained discount")
	check(g.discard(g.hands[0][0]) and g.item_wait(0,id)==3 and g.item_wait(0,Cards.Id.ONE_STEP)==-1,"spent item stays spent")

func _cooldown_cycle() -> void:
	var left := add_pack_card("left",[
		{"on":"before_discard","action":"item","kind":"choice","name":"左","modes":["shift"],"cooldown":1},
		{"on":"on_item","action":"reduce_wait","target":"self","value":1},
		{"on":"on_item","action":"reduce_wait","target":"others","value":1}])
	var shift := {"on":"before_discard","action":"item","kind":"choice","name":"右","modes":["shift"],"cooldown":1}
	var right := add_pack_card("right",[shift])
	var g := with_cards([left,right])
	g.start_hand()
	g.hands[0] = [0,2,3,4,5,6,9,10,11,13,15,16,17,21]
	g.drawn = 21
	g.wildcard = 33
	check(Cards.can_add([right],left),"partial cooldown synergy is legal")
	for card in [left,right,left]:
		check(Edits.apply(g,0,card,false,0,[0],0),"allow a recharge per item")
	var state := MatchState.new()
	state.game = g
	var restored := MatchState.new()
	check(restored.restore(state.save()),"save between recharges")
	g = restored.game
	check(Edits.apply(g,0,right,false,0,[0],0) and g.hands[0][0]==0,"second shift restores the same hand")
	check(g.item_wait(0,left)==1 and g.item_wait(0,right)==1 and not Edits.apply(g,0,left,false,0,[0],0),"no circular recharges across reconnect")
	check(g.discard(21) and g.item_wait(0,left)==0 and g.item_wait(0,right)==0,"discard restores normal cooldown")
	g.turn = 0
	g.hands[0].append(21)
	g.drawn = 21
	g.phase = Round.Phase.DISCARD
	check(Edits.apply(g,0,left,false,0,[0],0) and Edits.apply(g,0,right,false,0,[0],0) and g.item_wait(0,left)==0,"new turn permits another full recharge")
	shift.limit = 3
	var limited := add_pack_card("finite",[shift])
	g = with_cards([left,limited])
	g.start_hand()
	g.hands[0] = [0,2,3,4,5,6,9,10,11,13,15,16,17,21]
	g.wildcard = 33
	for card in [limited,left,limited,left,limited]:
		check(Edits.apply(g,0,card,false,0,[0],0),"finite charges can be refilled more than once")
	check(g.item_wait(0,limited)==-1,"a reduction never restores spent charges")

func _repeat() -> void:
	var id := add_pack_card("replay",[
		{"on":"before_discard","action":"item","kind":"choice","name":"复","modes":["within"],"replay":true,"cooldown":1,"limit":1}])
	var other := Cards.Id.MANY_RIVERS
	var g := with_cards([id,other,Cards.Id.FORGE])
	g.start_hand()
	g.hands[0] = range(14)
	g.wildcard = 33
	g.drawn = 13
	g.rivers[2] = [23,25,28]
	check(g.use_item(1,-1,Cards.Id.FORGE) and Edits.context(g,0,id).modes.size()==1,"cannot repeat joker creation")
	check(Edits.apply(g,0,other,false,0,[g.hands[0].find(13)],0),"initial borrowed tile")
	var data := Edits.normalize(JSON.parse_string(JSON.stringify(Edits.context(g,0,id))))
	var idx: int = data.hand.find(23)
	check(data.modes.size()==2 and Edits.eligible(data,1)==[idx] and Edits.targets(data,1,[idx])==[[25],[28]],"respect original targets and drawn restriction")
	check(not Edits.apply(g,0,id,false,1,[0],0) and Edits.apply(g,0,id,false,1,[idx],0),"mirror command revalidated")
	var e := Cards.trait_for(other,"item")
	check(g.drawn==25 and g.item_wait(0,id)==-1 and Effects.spent(g.powers[0],other,e)==1 and g.item_wait(0,other)==1,"original charges untouched")
	check(Effects.used_targets(g.powers[0],other,e)==[23,25],"new target is reserved")
	g = with_cards([id,Cards.Id.CHEF,Cards.Id.COPY])
	g.start_hand()
	g.hands[0] = range(14)
	g.wildcard = 33
	check(g.use_item(1,2,Cards.Id.CHEF) and g.use_item(2,3,Cards.Id.COPY),"legacy sources")
	data = Edits.context(g,0,id)
	check(data.modes.size()==3 and data.modes[1].kind=="roll_suit" and data.modes[2].kind=="copy","legacy modes")
	check(Edits.apply(g,0,id,false,1,[0],3) and g.hands[0].back() in range(27,33),"random class stays random")
