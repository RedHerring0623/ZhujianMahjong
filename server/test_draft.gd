extends SceneTree

const MatchState = preload("match.gd")
const Cards = preload("res://game/augments.gd")
const Draft = MatchState.Draft
const Board = preload("res://ui/online_board.gd")
const Phone = preload("res://ui/phone.gd")
const BOTS := [1,2,3]
const MEMBERS := [{"name":"我"},{"name":"右家"},{"name":"对家"},{"name":"左家"}]
var failures := 0
var checks := 0
var repeats := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures<20:
			printerr("FAIL: ",label)

func _run() -> void:
	_odds()
	_all_sequences()
	_checkpoint()
	await _panel(false)
	await _panel(true)
	await _decisions(false)
	await _decisions(true)
	print("Draft weights, seen cards, refresh, JSON and UI: %d checks, %d fallback cards, %d failures."%[checks,repeats,failures])
	quit(int(failures>0))

func _odds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 47
	var data = JSON.parse_string(FileAccess.get_file_as_string(Draft.PATH))
	check(Draft.validate(data).is_empty(),"shipping probability file is valid")
	var malformed: Dictionary = data.duplicate(true)
	malformed.gold.erase("gold_gold")
	check(not Draft.validate(malformed).is_empty(),"missing branch")
	for invalid in ["50",false,-0.1,100.01,NAN]:
		malformed = data.duplicate(true)
		malformed.first.silver = invalid
		check(not Draft.validate(malformed).is_empty(),"reject invalid probability")
	for tier in Draft.TIERS:
		for branch in Draft.OPTIONS[tier]:
			var forced: Dictionary = data.duplicate(true)
			for key in forced.first:
				forced.first[key] = int(key==tier)
			for key in forced[tier]:
				forced[tier][key] = int(key==branch)
			var rolled := Draft.schedule(rng,forced)
			check(rolled[0]==Draft.TIERS.find(tier) and branch==Draft.TIERS[rolled[1]]+"_"+Draft.TIERS[rolled[2]],"force sequence "+tier+" "+branch)
	var counts := {}
	var total := 100000
	for i in total:
		var plan := Draft.schedule(rng,data)
		var key: String = Draft.TIERS[plan[0]]
		var tail: String = Draft.TIERS[plan[1]]+"_"+Draft.TIERS[plan[2]]
		counts[key] = counts.get(key,0)+1
		counts[key+tail] = counts.get(key+tail,0)+1
	for group in Draft.OPTIONS:
		var weight: float = data[group].values().reduce(func(a,b):return a+b,0.0)
		var n: int = total if group=="first" else counts.get(group,0)
		for key in Draft.OPTIONS[group]:
			var p: float = data[group][key]/weight
			var observed: int = counts.get(key if group=="first" else group+key,0)
			check(absf(observed-p*n)<=6*sqrt(maxf(0,n*p*(1.0-p)))+1,"conditional distribution "+group+" "+key)
	print("100000 opening rolls: ",[counts.get("silver",0),counts.get("gold",0),counts.get("prismatic",0)])

func _all_sequences() -> void:
	for first in Draft.TIERS:
		for tail in Draft.OPTIONS[first]:
			var path: PackedStringArray = tail.split("_")
			var plan := [Draft.TIERS.find(first),Draft.TIERS.find(path[0]),Draft.TIERS.find(path[1])]
			var state := MatchState.new()
			state.game.rng.seed = 7+plan[0]*9+plan[1]*3+plan[2]
			state.draft_data.plan = plan.duplicate()
			var shown := [[],[],[],[]]
			for index in 3:
				state.game.number = index
				state.draft()
				var wall_seed: int = state.game.rng.state
				for seat in 4:
					var owned: Array = state.game.cards_for(seat)
					var fresh := Cards.official_ids.filter(func(id): return Cards.CARDS[id].tier==plan[index] and Cards.can_add(owned,id) and id not in shown[seat])
					var visible := []
					check(state.view(seat).rerolls==[true,true,true],"each new draft recharges all positions")
					for step in 6:
						var slot: int = step if step<3 else [2,0,1][step-3]
						if step>=3:
							var before: Array = state.offers[seat].duplicate()
							var action := {"op":"reroll","value":slot}
							check(state.move(seat,action) and not state.move(seat,action),"one success per position")
							for other in 3:
								check((state.offers[seat][other]!=before[other])==(slot==other),"only selected card changes")
							check(not state.move(seat,{"op":"pick","value":before[slot]}),"cannot select the replaced face")
						var card: int = state.offers[seat][slot]
						check(Cards.CARDS[card].tier==plan[index] and Cards.can_add(owned,card),"same tier at all seats, always legal")
						check(not visible.has(card),"no duplicate within the round")
						if shown[seat].has(card):
							repeats += 1
							check(fresh.is_empty(),"recycle a past offer only after all legal unseen faces")
						else:
							fresh.erase(card)
							shown[seat].append(card)
						visible.append(card)
					check(state.view(seat).rerolls==[false,false,false],"all slots spent")
					state.game.augment_pools[seat].append(state.offers[seat][seat%3])
				check(state.game.rng.state==wall_seed,"reroll order cannot change the wall")
	# The full deck now has more than 18 prismatic cards. Exercise the
	# fallback independently using the original, smaller official catalog.
	var small := Cards.official_ids.filter(func(id): return id<=Cards.Id.WINTER_FRIENDS)
	var g := MatchState.new().game
	g.rng.seed = 911
	var schedule := Draft.initial(g)
	schedule.plan = [2,2,2]
	var past := []
	for hand in 3:
		g.number = hand
		var choices: Array = Draft.deal(g,small,false,schedule)[0]
		var visible := choices.duplicate()
		for slot in 3:
			check(Draft.reroll(g,small,false,schedule,0,choices,slot),"small deck refresh")
			visible.append(choices[slot])
		for id in visible:
			if id in past:
				check(past.size()==17,"legacy prismatic deck fully exhausted before reuse")
				repeats += 1
			else:
				past.append(id)
	check(past.size()==17 and repeats>0,"three full prismatic rerolls exhaust the original catalog")

func _json(value):
	return JSON.parse_string(JSON.stringify(value))

func _step(state: String, action: Dictionary) -> Dictionary:
	return _json(MatchState.new().process_command(_json({"state":state,"action":action,"seat":0,"bots":BOTS})))

func _checkpoint() -> void:
	var s := MatchState.new()
	s.game.rng.seed = 83
	s.draft()
	var saved := s.save()
	for slot in [-1,3,1.4,"0",false]:
		check(not s.move(0,{"op":"reroll","value":slot}) and saved==s.save(),"bad slot changes nothing")
	var original := s.view(2)
	check(s.move(0,{"op":"reroll","value":2}) and s.view(2)==original,"other seats do not see or spend a refresh")
	var restored := MatchState.new()
	check(restored.restore(s.save()) and restored.view(0)==s.view(0),"preserve refresh and private offers")
	check(not restored.move(0,{"op":"reroll","value":2}),"spent after reconnect")
	check(restored.move(0,{"op":"pick","value":restored.offers[0][0]}) and not restored.move(0,{"op":"reroll","value":0}),"pick closes the draft")
	var old: Array = Marshalls.base64_to_variant(saved)
	old.resize(11)
	var legacy := MatchState.new()
	check(legacy.restore(Marshalls.variant_to_base64(old)) and legacy.offers==old[3],"legacy draft unchanged")
	check(legacy.move(0,{"op":"reroll","value":1}) and legacy.offers[0][1] not in old[3][0],"legacy refresh avoids all visible offers")

func _click(node: Control) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = node.get_global_rect().get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event,true)

func _capture(name: String) -> void:
	if OS.get_cmdline_user_args().has("--captures") and DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		var path := ProjectSettings.globalize_path("res://../build/mod-tests").simplify_path()
		DirAccess.make_dir_recursive_absolute(path)
		root.get_texture().get_image().save_png(path+"/"+name+".png")

func _find_button(node: Node, prefix: String) -> Button:
	for button in node.find_children("*","Button",true,false):
		if button.text.begins_with(prefix):
			return button
	return null

func _present_move(board: Board, result: Dictionary, revision: int) -> void:
	var view: Dictionary = result.views[0]
	for event in view.events:
		event.rev = revision
	var next := {"code":"TEST","rev":revision,"game":view,"members":MEMBERS}
	board.update_room(next)
	board.update_room(_json(next))
	for i in 36:
		if board.motion.actions_ready():
			return
		board._process(3.0)
	check(false,"event playback stalled")

func _decisions(mobile: bool) -> void:
	Phone.active = mobile
	var state := MatchState.new()
	var g := state.game
	state.stage = "play"
	g.augment_pools[0] = [Cards.Id.ABACUS,Cards.Id.EMPTY_CITY,Cards.Id.NINE_GRID]
	g.augment = Cards.Id.ABACUS
	g.number = 3
	g.dealer = 0
	g.rng.seed = 51
	g.phase = g.Phase.DISCARD
	g.hands[0] = [0,1,2,9,11,13,22,26,27,28,29,30,31,32]
	g.drawn = 32
	g.wildcard = 33
	for seat in BOTS:
		g.hands[seat] = [0,1,2,3,4,5,9,10,11,18,19,20,27]
		g.powers[seat].listening = true
	g.wall = [6,7,8,21,24,23,23,23]
	for face in [0,24,19,3,11]:
		g.rivers[0].append(face)
		g.Effects.discard(g,[face],false)
	var board := Board.new()
	board.size = Phone.BASE
	board.room = _json({"code":"TEST","rev":1,"game":state.view(0),"members":MEMBERS})
	var commands := []
	board.play.connect(func(cmd): commands.append(cmd))
	root.add_child(board)
	board.set_process(false)
	await process_frame
	var prefix := "mobile" if mobile else "desktop"
	_click(_find_button(board.controls,"九宫连珠"))
	await _capture(prefix+"-lines")
	_click(_find_button(board.controls.get_node("AugmentDecision"),"返回"))
	_click(board.item_bar.toggle)
	var panel: Board.Decision = board.controls.get_node("AugmentDecision")
	_click(_find_button(panel,"分配点数"))
	for i in [0,5,7]:
		_click(panel.get_children().filter(func(n):return n.get_meta("index",-1)==i)[0])
	board.update_room(_json(board.room))
	check(panel.chosen==[0,5,7] and panel.options.size()>10,"selection survives polling across pages")
	_click(_find_button(panel,"下一页"))
	_click(panel.get_children().filter(func(n):return n.has_meta("option"))[0])
	await _capture(prefix+"-edit")
	_click(_find_button(panel,"确认使用"))
	check(commands.size()==1 and commands[0].op=="item","three-tile action from real JSON board")
	var result := _step(state.save(),commands.back())
	var event: Dictionary = result.views[1].events[0]
	check(event.kind=="augment" and event.before.is_empty() and event.after.is_empty(),"private edited tiles removed from opponent replay")
	_present_move(board,result,2)
	await process_frame
	check(board.g.item_waits[str(g.augment)]==4 and Array(PackedInt32Array(board.g.risk.danger))==[27],"risk and cooldown refresh after edit "+str([board.g.item_waits,board.g.risk]))
	_click(_find_button(board.controls,"横放"))
	panel = board.controls.get_node("AugmentDecision")
	_click(panel.get_children().filter(func(n):return n is Board.HandTile and n.tile==27)[0])
	await _capture(prefix+"-guard")
	_click(_find_button(panel,"确认横放"))
	check(commands.size()==2 and commands.back().op=="guard" and commands.back().tiles==[27],"protected discard command")
	result = _step(result.state,commands.back())
	var view: Dictionary = result.views[0]
	check(view.events.filter(func(e):return e.kind=="discard").size()==4 and view.events.back().kind=="draw" and view.events.back().owner==0,"guard through three bot replies to next pickup")
	_present_move(board,result,3)
	check(board.g.has("risk") and Array(PackedInt32Array(board.g.guarded[0]))==[5] and board.g.risk.guard==0 and board.g.actor==0,"guarded river index and charge after playback")
	for seat in BOTS:
		check(not result.views[seat].has("risk") and not result.views[seat].has("edits") and result.views[seat].has("guarded") and Array(PackedInt32Array(result.views[seat].guarded[0]))==[5],"sideways discard public, ability previews private")
	await _capture(prefix+"-next")
	board.queue_free()
	await process_frame

func _panel(mobile: bool) -> void:
	Phone.active = mobile
	var s := MatchState.new()
	s.game.rng.seed = 82
	s.draft_data.plan = [2,1,2] if mobile else [1,0,2]
	s.draft()
	s.run_bots(BOTS)
	var room := {"rev":1,"code":"TEST","game":_json(s.view(0)),"local":mobile}
	var board := Board.new()
	board.size = Phone.BASE
	board.room = room
	var moves := []
	board.play.connect(func(cmd): moves.append(cmd))
	root.add_child(board)
	await process_frame
	var panel := board.draft_panel
	check(panel.faces.size()==3 and panel.refresh_buttons.size()==3,"three cards and independent buttons")
	var prefix := "mobile" if mobile else "desktop"
	await _capture(prefix+"-draft")
	for i in 3:
		var card := panel.faces[i].get_global_rect()
		var button := panel.refresh_buttons[i].get_global_rect()
		check(is_equal_approx(card.get_center().x,button.get_center().x) and button.position.y>card.end.y,"button centered below card %s / %s"%[card,button])
		check(Rect2(0,0,1440,900).encloses(button) and (not mobile or button.size.y>=72),"touch target fits")
	var slot := 1
	var action := panel.refresh_buttons[slot]
	var ids := panel.faces.map(func(face): return face.card_id)
	_click(action)
	action.pressed.emit()
	panel.faces[0].pressed.emit()
	check(moves.size()==1 and moves[0].op=="reroll" and moves[0].value==slot and action.busy,"duplicate clicks locked before response")
	board.retry_unconfirmed_pick()
	check(not action.disabled and panel.waiting_slot==-1 and panel.offers==room.game.offers,"failed request can retry")
	_click(action)
	var result := _step(s.save(),moves.back())
	var view: Dictionary = result.views[0]
	for key in ["plan","seen","reserve","spent","draft_data"]:
		check(not view.has(key),"no future selections in JSON")
	var response := {"rev":2,"code":"TEST","game":view,"local":mobile}
	board.update_room(response)
	var motion := panel.faces[slot].motion
	check(panel.flipping and board.draft_panel==panel,"refresh animates in place")
	board.update_room(response)
	board.retry_unconfirmed_pick()
	check(panel.faces[slot].motion==motion and panel.flipping,"poll preserves flip")
	if motion:
		await motion.finished
	await process_frame
	check(panel.faces[slot].card_id==int(view.offers[slot]) and panel.faces[slot].card_id!=ids[slot],"new face after flip")
	check(panel.faces[0].card_id==ids[0] and panel.faces[2].card_id==ids[2],"unrelated cards untouched")
	check(action.disabled and action.spent and not panel.refresh_buttons[0].disabled and not panel.faces[slot].disabled,"spent button, selectable card")
	await _capture(prefix+"-refreshed")
	_click(action)
	_click(panel.faces[slot])
	await panel.chosen
	check(moves.size()==3 and moves.back().op=="pick" and moves.back().value==int(view.offers[slot]),"choose refreshed card once")
	result = _step(result.state,moves.back())
	check(result.stage=="play" and result.views[0].cards[0]==view.offers[slot],"referee starts chosen hand")
	board.queue_free()
	await process_frame
