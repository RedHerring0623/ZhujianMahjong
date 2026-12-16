extends SceneTree

# Independent API v1 cards, read through the player pack loader. Nothing in
# these tests depends on an official title, effect index or numeric card ID.
const Cards = preload("res://game/augments.gd")
const MatchState = preload("res://game/match_state.gd")
const Round = preload("res://game/round.gd")
const Fx = Round.Effects
const Edits = Round.Edits
const Decision = preload("res://ui/augment_decision.gd")
const Phone = preload("res://ui/phone.gd")
const Stargaze = preload("res://ui/stargaze.gd")
const ROOT := "user://decision-fixtures"
const WAIT := [0,1,2,3,4,5,9,10,11,18,19,20,27]
var failures := 0
var ids := {}

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",label)

func _save(path: String, value: Variant) -> void:
	var handle := FileAccess.open(ROOT+"/trial/"+path,FileAccess.WRITE)
	handle.store_string(JSON.stringify(value))
	handle.close()

func _load() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT+"/trial/augments"))
	var definitions := {
		"run":[{"on":"on_opening","action":"give_pairs","count":2,"pattern":"consecutive"}],
		"deal":[{"on":"on_opening","action":"give_pairs","count":3,"pattern":"same_rank"}],
		"change":[{"on":"on_acquire","action":"add_counter","name":"印","scope":"match","value":1},
			{"on":"after_deal","action":"prepare","kind":"sequence","name":"顺","cost":{"印":1}}],
		"scale":[{"on":"before_discard","action":"item","kind":"choice","modes":["balance","swap","shift"],"cooldown":2,"name":"变"}],
		"flower":[{"on":"on_table_flower","action":"add_counter","name":"花","value":1,"every":2,"limit":2},
			{"on":"before_discard","action":"item","kind":"choice","modes":["within","resuit"],"cooldown":1,"name":"换","cost":{"花":1}}],
		"recycle":[{"on":"before_discard","action":"item","kind":"choice","modes":["river"],"drawn_only":true,"unique_target":true,"limit":3,"cooldown":1,"name":"河"}],
		"kong":[{"on":"before_discard","action":"item","kind":"choice","modes":["concealed","added"],"limit":2,"cooldown":0,"name":"杠"},
			{"on":"on_kong","action":"choose_tail","count":2}],
		"inspect":[{"on":"before_discard","action":"risk","mode":"probe","count":1}],
		"cover":[{"on":"before_discard","action":"risk","mode":"reveal","limit":2}],
		"ready":[{"on":"before_draw","action":"winning_draw","draw":2},{"on":"before_discard","action":"withdraw_listen","limit":1}],
		"lines":[{"on":"on_discard","action":"collect_lines","lines":[[1,2],[2,3]],"value":3,"max":5}],
		"save":[{"on":"on_acquire","action":"add_bonus","value":3,"scope":"match"},
			{"on":"on_round_end","action":"clear_bonus","if":{"winner":true}}]}
	var manifest := {"name":"自定义决策","version":"1","id":"trial","api_version":1,"augments":[]}
	for key in definitions:
		var path: String = "augments/"+key+".json"
		manifest.augments.append(path)
		var row := {"id":key,"title":"例 "+key,"tier":"silver","icon":"ink:1","rule":"试验","effects":definitions[key]}
		if key in ["run","deal"]:
			row.group = "pairs"
		_save(path,row)
		ids[key] = Cards.Packs.numeric_id("trial:"+key)
	_save("mod.json",manifest)
	Cards.load_mods(ROOT)

func _initialize() -> void:
	_invalid()
	_load()
	if not Cards.errors.is_empty() or not Cards.CARDS.has(ids.run):
		printerr("FAIL: fixture pack failed ",Cards.errors)
		quit(1)
		return
	check(not Cards.can_add([ids.run],ids.deal),"namespace group")
	_opening()
	_edits()
	_kong()
	_protection()
	_listening()
	_bonuses()
	call_deferred("_ui")

func _ui() -> void:
	var controls := Control.new()
	root.add_child(controls)
	for mobile in [false,true]:
		Phone.active = mobile
		var stars := Stargaze.new()
		stars.choose_one = true
		stars.tiles = [8,34]
		stars.caption = "指定摸牌"
		var orders := []
		stars.confirmed.connect(func(v): orders.append(v))
		controls.add_child(stars)
		stars.slots[1].pressed.emit()
		check(stars.selected==1 and stars.slots[1].tile==34 and stars.order==[1,0],"select without moving physical tiles")
		for child in stars.get_children():
			if child is Button and child.text=="确认摸入": child.pressed.emit()
		check(orders==[[1,0]],"confirm chosen tile")
		stars.free()
		var s := _state([ids.scale,ids.cover,ids.lines])
		s.game.hands[1] = WAIT.duplicate()
		var view: Dictionary = _json(s.view(0))
		var commands := []
		var submit := func(cmd): commands.append(cmd)
		Decision.open(controls,"item",view.edits[str(ids.scale)],submit)
		var panel: Decision = controls.get_child(0)
		panel._pick(0)
		panel._pick(3)
		panel._pick(7)
		check(not panel.options.is_empty(),"edit after real JSON decoding")
		panel._target(0)
		await process_frame
		for child in panel.get_children():
			if child is Button:
				check(panel.panel.encloses(child.get_rect()) and (not mobile or child.size.y>=70),"button stays in decision panel "+str(child.get_rect()))
				if child.text=="确认使用":
					child.pressed.emit()
		check(commands.size()==1 and s.move(0,_json(commands.pop_back())),"panel confirms a legal edit")
		panel.cancel()
		Decision.open(controls,"guard",view,submit)
		panel = controls.get_child(0)
		panel._pick(8)
		for child in panel.get_children():
			if child is Button and child.text=="确认横放":
				child.pressed.emit()
		check(commands.size()==1 and commands[0].tiles==[27],"private risk selection")
		panel.cancel()
		Decision.open(controls,"grid",view.collections[0],submit)
		await process_frame
		controls.get_child(0).cancel()
		await process_frame
	controls.free()
	print("Shared decision API, private JSON and player pack: %d failures."%failures)
	quit(int(failures>0))

func _invalid() -> void:
	for bad in [
		{"on":"on_opening","action":"give_pairs","count":5,"pattern":"consecutive"},
		{"on":"on_opening","action":"give_pairs","count":2,"pattern":"same_rank"},
		{"on":"on_opening","action":"give_pairs","count":3,"pattern":"invalid"},
		{"on":"before_discard","action":"item","kind":"choice","name":"改","cooldown":1},
		{"on":"before_discard","action":"item","kind":"choice","modes":["shift","shift"],"name":"改","cooldown":1},
		{"on":"before_discard","action":"item","kind":"choice","modes":["balance"],"drawn_only":true,"name":"改","cooldown":1},
		{"on":"before_discard","action":"item","kind":"choice","modes":["missing"],"name":"改","cooldown":1},
		{"on":"before_discard","action":"item","kind":"choice","modes":["concealed"],"name":"杠","cooldown":0},
		{"on":"before_discard","action":"item","kind":"choice","modes":["concealed","shift"],"name":"改","cooldown":0,"limit":2},
		{"on":"after_deal","action":"prepare","name":"开","kind":"sequence","count":2},
		{"on":"after_deal","action":"prepare","name":"开","kind":"resuit","cost":{"缺":1}},
		{"on":"on_kong","action":"choose_tail","count":6},
		{"on":"before_draw","action":"winning_draw","draw":0},
		{"on":"before_discard","action":"risk","mode":"probe"},
		{"on":"before_discard","action":"risk","mode":"warn","limit":2},
		{"on":"on_discard","action":"collect_lines","lines":[[1,2],[2,1]],"value":2,"max":4},
		{"on":"on_discard","action":"collect_lines","lines":[[1,0]],"value":2,"max":4},
		{"on":"on_discard","action":"collect_lines","lines":[[1,1]],"value":2,"max":4},
		{"on":"on_round_end","action":"clear_bonus"}]:
		check(Cards.Spec.compile_rules([bad]).has("error"),"reject "+str(bad))

func _state(cards: Array) -> MatchState:
	var state := MatchState.new()
	state.stage = "play"
	var g := state.game
	g.augment_pools[0] = cards
	g.augment = cards[0]
	g.phase = Round.Phase.DISCARD
	g.hands[0] = [0,1,2,9,11,13,22,26,27,28,29,30,31,32]
	g.wall = [31,32,2,3,4,5,6,7,8]
	g.wildcard = 33
	g.number = 1
	g.drawn = 32
	g.rng.seed = 37
	return state

func _restore(state: MatchState) -> MatchState:
	var restored := MatchState.new()
	check(restored.restore(state.save()),"checkpoint restoration")
	return restored

func _json(value):
	return JSON.parse_string(JSON.stringify(value))

func _opening() -> void:
	var state := _state([ids.run,ids.change])
	state.game.number = 0
	state.game._deal_four([[],[],[],[]])
	check(state.game.phase==Round.Phase.SUIT and state.game.hands[0].is_empty(),"suit before seeing hand")
	check(not state.view(1).has("suits") and state.view(0).suits.size()==3,"suit is a private choice")
	state = _restore(state)
	check(not state.move(1,{"op":"choose_suit","value":2}) and not state.move(0,{"op":"choose_suit","value":3}),"seat and suit checks")
	check(state.move(0,_json({"op":"choose_suit","value":2})),"make suit choice")
	check(state.game.phase==Round.Phase.PREPARE and state.game.hands[0].size()==13,"prepare before dealer draw")
	check(state.game.wall.size()+state.game.flowers.reduce(func(n,a):return n+a.size(),0)==96,"four external gifts")
	state = _restore(state)
	var data := Edits.normalize(_json(state.view(0)).prepare)
	var source: Array = data.sources.slice(0,3)
	var targets := Edits.targets(data,0,source)
	check(not targets.is_empty() and not state.view(1).has("prepare"),"private target grid")
	var saved := state.save()
	check(not state.move(0,{"op":"prepare","tiles":source,"value":0,"extra":99}) and state.save()==saved,"bad preparation costs nothing")
	check(state.move(0,_json({"op":"prepare","tiles":source,"value":0,"extra":0})),"paid selection")
	check(state.game.phase==Round.Phase.DISCARD and state.game.hands[0].size()==14 and Fx.counter(state.game.powers[0],ids.change,"印")==0,"spend before draw")
	state.game._deal_four([[],[],[],[]])
	state.move(0,{"op":"choose_suit","value":1})
	check(state.game.phase==Round.Phase.DISCARD,"spent resource not granted a second time")

func _edits() -> void:
	var state := _state([ids.scale,ids.flower])
	var g := state.game
	g.hands[0] = [0,0,4,13,26,28]
	g.drawn = 26
	g.double_draws = [13,26]
	g.powers[0].locked_tiles = [0]
	g.bench = [4,-1]
	Fx.flower(g,0)
	check(g.item_wait(0,ids.flower)==-2,"table counter not yet ready")
	Fx.flower(g,2)
	check(g.item_wait(0,ids.flower)==0,"other player's flower completes the pair")
	var edit := Edits.normalize(_json(state.view(0)).edits[str(ids.scale)])
	var indices := [1,3,4]
	var all := Edits.targets(edit,0,indices)
	var option := all.find([3,13,23])
	check(option>=0 and Edits.targets(edit,0,[0,3]).is_empty(),"balanced sum and protected source")
	var cmd := {"op":"item","value":0,"extra":option,"card":ids.scale,"tiles":indices}
	var saved := state.save()
	for bad in [[0,3,4],[1,1,4],[1,3,9],[1,3,4.5],[-1,3,4]]:
		var invalid := cmd.duplicate()
		invalid.tiles = bad
		check(not state.move(0,invalid) and state.save()==saved,"bad selection kept checkpoint "+str(bad))
	check(state.move(0,_json(cmd)) and not state.move(0,cmd),"recharge cannot be bypassed")
	check(g.hands[0]==[0,3,4,13,23,28] and g.double_draws==[13,23] and g.drawn==23 and g.locked_tiles==[0],"simultaneous changes preserve copy identity")
	check(g.item_wait(0,ids.scale)==2,"physical cooldown")
	check(state.move(0,{"op":"item","value":0,"extra":0,"card":ids.flower,"tiles":[2]}) and g.bench==[0,-1],"bench conversion and payment")
	check(Fx.counter(g.powers[0],ids.flower,"花")==0,"resource paid")
	check(g.discard_pair([23,13]) and g.item_wait(0,ids.scale)==0,"double discard recharges")
	state = _state([ids.recycle])
	g = state.game
	g.rivers[2] = [12,14]
	g.hands[0] = [3,5,5]
	g._draw(0)
	cmd = {"op":"item","value":0,"extra":0,"card":ids.recycle,"tiles":[0]}
	check(not state.move(0,cmd),"only new tile can be replaced")
	cmd.tiles = [3]
	check(state.move(0,cmd) and g.drawn==12 and g.rivers[2]==[12,14],"borrow without taking from river")
	g.discard(12)
	g._draw(0)
	state = _restore(state)
	edit = state.view(0).edits[str(ids.recycle)]
	check(Edits.targets(edit,0,[3])==[[14]],"target is spent across reconnect")
	state.game._draw(0,true)
	check(not state.view(0).has("edits"),"supplement is not active draw")

func _kong() -> void:
	var state := _state([ids.kong])
	var g := state.game
	g.hands[0] = [3,3,3,8]
	g.drawn = 8
	g.wall = [31,34,5,6]
	check(state.move(0,{"op":"item","card":ids.kong,"tiles":[3],"value":0,"extra":0}),"complete concealed kong")
	check(g.phase==Round.Phase.SUPPLEMENT and state.view(0).tail==[31,34] and not state.view(1).has("tail"),"private tail")
	state = _restore(state)
	check(not state.move(0,{"op":"supplement","value":2}),"only advertised tail")
	check(state.move(0,{"op":"supplement","value":1}) and state.game.drawn==31 and state.game.wall==[5,6] and not state.game.kong_draw,"flower continues from untouched tail")
	check(state.game.item_wait(0,ids.kong)==0,"limited kong-only item needs no discard between supplements")
	state = _state([ids.kong])
	g = state.game
	g.melds[0] = [{"kind":"pung","tiles":[27,27,27]}]
	g.hands[0] = [0,1,2,3,4,5,6,7,8,9,32]
	g.hands[1] = WAIT.duplicate()
	check(state.move(0,{"op":"item","card":ids.kong,"tiles":[0],"value":1,"extra":0}) and g.rob_kong,"add kong enters normal arbitration")
	g.resolve({1:{"kind":"win"}})
	check(g.winner==1 and g.melds[0][0].kind=="pung" and g.wall.size()==9,"robbery cancels kong and supplement")

func _protection() -> void:
	var s := _state([ids.inspect])
	s.game.hands[1] = WAIT.duplicate()
	check(s.view(0).risk.warning and s.view(0).risk.danger.is_empty() and not s.view(1).has("risk"),"warning reveals no faces")
	check(not s.move(0,{"op":"probe","value":33}) and s.move(0,{"op":"probe","value":27}),"probe only playable face")
	s = _restore(s)
	check(not s.move(0,{"op":"probe","value":28}) and s.view(0).risk.danger==[27],"probe budget survives restoring")
	s = _state([ids.cover])
	var g := s.game
	g.hands[1] = WAIT.duplicate()
	g.hands[2] = [27,27,27]
	check(not s.move(0,{"op":"guard","tiles":[28]}),"cannot protect safe tile")
	check(s.move(0,{"op":"guard","tiles":[27]}) and g.claims(1).is_empty() and g.claims(2).is_empty(),"no calls on guarded discard")
	g.resolve({1:{"kind":"win","tile":27}})
	check(g.winner==-1 and g.rivers[0]==[27] and g.powers[0].guarded==[0],"injected response ignored")
	g.turn = 0
	g.phase = Round.Phase.DISCARD
	g.hands[0] = [27,27,28]
	g.hands[1] = WAIT.duplicate()
	g.double_draws = [27,27]
	check(s.move(0,{"op":"guard","tiles":[27,27]}) and not g.claims(2).is_empty(),"second identical copy remains claimable")
	g.resolve({2:{"kind":"pung"}})
	check(g.rivers[0]==[27,27] and g.powers[0].guarded==[0,1],"claimed copy was unprotected")

func _listening() -> void:
	var s := _state([ids.ready])
	var g := s.game
	g.hands[0] = WAIT+[29]
	g.drawn = 29
	g.wall = [27,31,30,28]
	check(g.declare_listen(0,[29]),"declare listening")
	g._draw(0)
	check(not g.can_self_win() and s.view(0).withdraw,"pause before automatic discard")
	check(s.move(0,{"op":"withdraw"}) and not g.listening(0),"resume manual actions")
	check(g.declare_listen(0,[28]),"declare again")
	g._draw(0)
	check(not s.move(0,{"op":"withdraw"}) and g.discard_pickup(),"one withdrawal only")
	g._draw(0)
	check(g.drawn==27 and g.can_self_win() and g.wall==[31],"targeted physical winning draw")
	g.discard_pickup()
	g._draw(0)
	check(g.drawn==31,"no repeat")

func _bonuses() -> void:
	var s := _state([ids.lines,ids.save])
	var g := s.game
	g.number = 0
	g.start_hand()
	Fx.discard(g,[0,9],false)
	check(g.powers[0].bonus==3,"same rank is not a completed line")
	Fx.discard(g,[10,20],false)
	Fx.discard(g,[2,27],false)
	check(g.powers[0].bonus==8 and Fx.bonus_for(g.powers[0],ids.lines)==5,"overlapping lines, cap and repetitions")
	g.winner = 0
	Fx.finish(g)
	g.start_hand()
	check(g.powers[0].bonus==0,"bank cleared for winner, lines reset")
