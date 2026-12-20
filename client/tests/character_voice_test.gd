extends SceneTree

const Voice = preload("res://ui/table_voice.gd")
const Board = preload("res://ui/online_board.gd")
const Motion = preload("res://ui/table_motion.gd")
const Hex = preload("res://game/local_hex.gd")
const Store = preload("res://game/local_store.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func _expect(voice: Voice, take: String, message: String) -> void:
	var active := ""
	if voice.player and voice.player.playing:
		active = voice.player.stream.resource_path.get_file().get_basename()
	check(active==take,message+" expected "+take+", got "+active)

func _finish_line(voice: Voice) -> void:
	voice.player.stop()
	voice.player.finished.emit()

func _run() -> void:
	var voice := Voice.new()
	root.add_child(voice)
	_resources(voice)
	_standard_match()
	_local_match()
	_weave_win()
	_actions(voice)
	_discards(voice)
	_claim_during_throw()
	_drummer()
	_chow_then_weave()
	_umbrella()
	_chime()
	_priorities()
	_wins(voice)
	_reveal(voice)
	_final_scores()
	voice.free()
	if OS.get_cmdline_user_args().has("--mix"):
		await _mix()
	# Let the mixer release its last playback before closing the test process.
	await create_timer(1.0).timeout
	print("Character voice: %d failures."%failures)
	quit(int(failures>0))

func _resources(voice: Voice) -> void:
	var roles := {1:"QL",2:"XM",3:"TY",4:"YS",5:"AM"}
	for id in roles:
		var prefix: String = roles[id]
		var remaining := []
		for i in range(1,31):
			remaining.append("%02d"%i)
		for i in range(1,35):
			remaining.append("P%02d"%i)
		for takes in Voice.BANKS[id].lines.values():
			for take in takes:
				var path := Voice.path_for(prefix,take[0])
				var clip := load(path) as AudioStreamMP3
				check(clip!=null and not clip.loop and clip.get_length()>take[1]+0.35,"usable non-looping recording "+path)
				check(remaining.has(take[0]),"unique take "+path)
				remaining.erase(take[0])
		check(remaining.is_empty(),"every recording has a cue for "+prefix)
		voice.preview(id)
		_expect(voice,prefix+"01","role preview")
	voice.preview(0)
	_expect(voice,"","no voice in an ordinary game")

func _standard_match() -> void:
	var db := Store.new(":memory:")
	check(db.set_preferred_character(5) and db.set_enabled(Store.SKILLS,true),"select the chime and enable hex skills")
	for enabled in [true,false]:
		check(db.set_enabled(Store.VOICES,enabled),"set local speech")
		var table = preload("res://table.tscn").instantiate()
		table.store = db
		root.add_child(table)
		table.set_process(false)
		var g: Store.Round = table.game
		check(g.characters==[0,0,0,0] and g.technique_for(0).is_empty(),"speech cannot grant standard skills")
		table._process(0.05)
		_expect(table.voice,"AM04" if enabled else "","standard dealer greeting")
		table.voice.stop()
		table.motion.reset()
		g.wildcard = 33
		g.hands = [[0,1,3,4,7,8,10,12,15,19,25,27,32],[],[],[2]]
		g.turn = 3
		table._play_discard(2,Board.Layout.back_slot(3,0,1))
		table._process(0.05)
		_expect(table.voice,"TYP03" if enabled else "","left bot calls its own public discard")
		table._process(1)
		table._resolve({"kind":"chow","first":1})
		table._process(0.05)
		_expect(table.voice,"AM06" if enabled else "","chosen voice for a chow")
		table._process(1)
		table.voice.stop()
		table._play_discard(32,Board.Layout.hand_slot(10,11,0))
		table._process(0.05)
		_expect(table.voice,"AMP33" if enabled else "","chosen voice for the player's tile")
		table._process(1)
		g.wall.clear()
		g._draw(1)
		table._refresh()
		_expect(table.voice,"AM27" if enabled else "","standard draw result")
		check(not db.records(1)[0].history[0].has("characters"),"no voice roster in standard history")
		table.free()

func _local_match() -> void:
	var db := Store.new(":memory:")
	var session := Hex.new(db)
	check(db.set_preferred_character(1) and db.set_enabled(Store.SKILLS,true) and session.load_room() and session.enter(),"start as the weaver")
	var board := Board.new()
	board.room = session.room
	root.add_child(board)
	board.set_process(false)
	_expect(board.voice,"","local draft does not repeat the menu selection")
	check(session.play({"op":"pick","value":session.room.game.offers[0]},1),"choose an augment")
	board.update_room(session.room)
	_expect(board.voice,"QL05","accepted draft pick")
	if session.room.game.has("suits"):
		check(session.play({"op":"choose_suit","value":session.room.game.suits[0]},session.room.rev),"finish the pre-deal choice")
		board.update_room(session.room)
	board._process(0.05)
	board.update_room(session.room.duplicate(true))
	board.refresh()
	_expect(board.voice,"QL05","dealing does not interrupt the pick")
	_finish_line(board.voice)
	_expect(board.voice,"QL04","dealer replaces the opening greeting")
	_finish_line(board.voice)
	_expect(board.voice,"","no duplicate pick or greeting")
	board.free()
	var resumed := Board.new()
	resumed.room = JSON.parse_string(JSON.stringify(session.room))
	root.add_child(resumed)
	_expect(resumed.voice,"","no stale sounds on reconnect")
	resumed.free()

func _packet(state: Hex.LocalState, seat: int, rev: int) -> Dictionary:
	var members := Hex.NAMES.map(func(n): return {"name":n})
	var view := state.view(seat)
	for event in view.events:
		event.rev = rev
	return JSON.parse_string(JSON.stringify({"code":"320114","game":view,"members":members,"seat":seat,"rev":rev}))

func _weave_win() -> void:
	var state := Hex.LocalState.new()
	var g := state.game
	g.characters = [1,2,3,4]
	g.multiplayer_names = Hex.NAMES
	g.rng.seed = 123
	g.start_hand()
	g.hands[0] = [0,1,2,6,7,8,12,13,14,19,20,26,27,27]
	g.drawn = 26
	g.wildcard = 33
	g.opening_draw = false
	g.rivers = [[3],[],[],[]]
	state.stage = "play"
	state.events = [[],[],[],[]]
	var boards := [Board.new(),Board.new()]
	for seat in 2:
		var board: Board = boards[seat]
		board.room = _packet(state,seat,1)
		root.add_child(board)
		board.set_process(false)
	g.rivers[1].append(12)
	for seat in 2:
		boards[seat].update_room(_packet(state,seat,2))
	_expect(boards[0].voice,"QL15","only the owner hears the legal edit")
	_expect(boards[1].voice,"","private hint does not leak")
	check(state.move(0,{"op":"technique","value":11,"extra":21}),"change nine bamboo to four")
	for seat in 2:
		var board: Board = boards[seat]
		var packet := _packet(state,seat,3)
		board.update_room(packet)
		board._process(0.1)
		board.refresh()
		board.update_room(packet)
		board._process(1.0)
		_expect(board.voice,"QL16","same public line on both views")
	state.events = [[],[],[],[]]
	check(state.move(0,{"op":"win"}),"weave completes a winning hand")
	state.advance()
	for seat in 2:
		var board: Board = boards[seat]
		board.update_room(_packet(state,seat,4))
		_expect(board.voice,"QL19","weave win immediately takes priority over the skill and ordinary self draw")
		_finish_line(board.voice)
		board.refresh()
		_expect(board.voice,"","no repeated win after refresh")
		board.free()

func _actions(voice: Voice) -> void:
	var view := {"characters":[2,3,1,4],"seat":2,"number":1,"dealer":0,"stage":"play","listening_seats":[false,false,false,false]}
	var e: Dictionary = JSON.parse_string(JSON.stringify({"view":view,"owner":0,"kind":Motion.Kind.DEAL}))
	voice.step(e,true,false)
	_expect(voice,"QL03","non-dealer greeting for this viewer")
	e.view.seat = 1.0
	e.owner = 2.0
	e.kind = Motion.Kind.MELD
	for item in [["chow","06"],["chow","07"],["pung","08"],["pung","09"],["kong","10"],["concealed","11"],["added","12"]]:
		e.meld_kind = item[0]
		voice.step(e,true,false)
		_expect(voice,"QL"+item[1],"public meld for the absolute actor")
		_finish_line(voice)
	voice.stop()
	e.kind = Motion.Kind.DISCARD
	e.view.listening_seats[2] = true
	voice.step(e,true,false)
	_expect(voice,"QL13","new listen declaration")
	voice.stop()
	voice.step(e,true,false)
	_expect(voice,"","automatic discards do not repeat a declaration")
	voice.ready_to_act(view)
	voice.step(e,true,false)
	_expect(voice,"QL14","new declaration after withdrawal")
	voice.stop()
	view.technique = {"kind":"river_complement","groups":[]}
	voice.ready_to_act(view)
	_expect(voice,"","no private hint without a legal move")
	view.technique.groups = [{"choices":[[1,22]]}]
	voice.ready_to_act(view)
	_expect(voice,"QL15","first legal change")
	voice.stop()
	voice.ready_to_act(view)
	_expect(voice,"","only one hint per hand")
	view.number = 2
	voice.ready_to_act(view)
	_expect(voice,"QL15","hint resets on a new hand")
	e.kind = Motion.Kind.TECHNIQUE
	e.skill = "river_complement"
	for take in ["16","17","18"]:
		voice.step(e,true,false)
		_expect(voice,"QL"+take,"weave variants")
		_finish_line(voice)
	voice.stop()
	voice.step(e,false,false)
	_expect(voice,"","skipped motion is quiet")

func _discards(voice: Voice) -> void:
	var frame := {"seat":2,"characters":[3,4,1,2],"wildcard":18,"number":2,"listening_seats":[false,false,false,false]}
	var e: Dictionary = JSON.parse_string(JSON.stringify({"kind":Motion.Kind.DISCARD,"owner":0,"view":frame,"tile":0}))
	voice.ready_to_act(e.view)
	for owner in 4:
		e.owner = float(owner)
		for tile in 34:
			e.tile = float(tile)
			voice.step(e,true,false)
			_expect(voice,["TY","YS","QL","XM"][owner]+"P%02d"%(tile+1),"printed discard, including joker")
			_finish_line(voice)
	e.owner = 0.0
	e.tile = 34.0
	voice.step(e,true,false)
	_expect(voice,"","flowers have no call")
	e.tile = 18.0
	e.companion = {"tile":0.0}
	voice.step(e,false,false)
	_expect(voice,"","skipped throw is silent")
	voice.step(e,true,false)
	_expect(voice,"TYP19","double discard first face")
	voice.step({"view":e.view,"owner":1.0,"kind":Motion.Kind.MELD,"meld_kind":"pung"},true,false)
	_expect(voice,"YS08","a public call supersedes both faces of a throw")
	voice.step(e,true,false)
	_expect(voice,"YS08","an ordinary throw cannot cut off speech")
	_finish_line(voice)
	_expect(voice,"","do not queue late discard names")
	e.owner = 1.0
	e.companion.tile = e.tile
	e.view.listening_seats[1] = true
	voice.step(e,true,false)
	_expect(voice,"YS13","listen replaces both names")
	_finish_line(voice)
	_expect(voice,"","no reports after the declaration")
	voice.step(e,true,false)
	for i in 2:
		_expect(voice,"YSP19","automatic discard calls identical copies in order")
		_finish_line(voice)
	_expect(voice,"","no third tile")

func _claim_during_throw() -> void:
	var voice := Voice.new()
	root.add_child(voice)
	var view := _outcome(1,1,0)
	view.listening_seats = [false,false,false,false]
	voice.step({"view":view,"owner":0,"kind":Motion.Kind.DISCARD,"tile":9.0,"companion":{"tile":33.0}},true,true)
	voice.result(view)
	voice.result(view)
	for take in ["TY22","QL26"]:
		_expect(voice,take,"a winning claim skips both faces and precedes the payer")
		_finish_line(voice)
	_expect(voice,"","no repeat after the settlement")
	voice.free()

func _drummer() -> void:
	for outcome in ["chow","expire","break"]:
		var state := Hex.LocalState.new()
		var g := state.game
		g.characters = [2,3,4,1]
		g.multiplayer_names = Hex.NAMES
		g.rng.seed = 146
		g.start_hand()
		g.wildcard = 33
		g.hands[0] = [0,1,2,3,4,5,11,12,21,23,26,29,31,31]
		g.drawn = 29
		g.wall = [9,8,7,6]
		state.stage = "play"
		state.events = [[],[],[],[]]
		check(state.move(0,{"op":"technique","value":11,"extra":12,"tiles":[29]}),"lead with three and four dots")
		state.events = [[],[],[],[]]
		if outcome=="chow":
			g.turn = 2
			g.offered = 13
			g.rivers[2] = [13]
			g.last_river_seat = 2
		else:
			g._draw(0)
		var board := Board.new()
		board.room = _packet(state,1,1)
		root.add_child(board)
		board.set_process(false)
		_expect(board.voice,"","reconnect with a live pair is silent")
		state.events = [[],[],[],[]]
		if outcome=="chow":
			g.resolve({0:{"kind":"chow","first":11}})
			board.update_room(_packet(state,1,2))
			board._process(0.1)
			_expect(board.voice,"","rewarded chow skips the ordinary chow line")
			board._process(1.0)
			board._process(0.1)
			_expect(board.voice,"XM17","the skill speaks on the reward animation")
			_finish_line(board.voice)
			_expect(board.voice,"","no second chow")
		else:
			check(g.discard(11 if outcome=="break" else 6),"retain or break the marked pair")
			board.update_room(_packet(state,1,2))
			board._process(0.1)
			_expect(board.voice,"XMP12" if outcome=="break" else "XMP07","ordinary discard during the countdown")
			_finish_line(board.voice)
			board._process(1.0)
			state.events = [[],[],[],[]]
			g._draw(0)
			var packet := _packet(state,1,3)
			board.update_room(packet)
			board._process(0.1)
			board.update_room(packet)
			_expect(board.voice,"XM19" if outcome=="expire" else "","only natural expiration on the second active pickup speaks")
		board.free()

func _chow_then_weave() -> void:
	# A bot can chow and choose an unrelated hand edit in a single reply.
	var state := Hex.LocalState.new()
	var g := state.game
	g.characters = [1,3,4,2]
	g.multiplayer_names = Hex.NAMES
	g.rng.seed = 146
	g.start_hand()
	g.wildcard = 33
	g.hands[0] = [0,1,2,3,4,5,11,12,21,23,26,31,31]
	g.turn = 3
	g.drawn = -1
	g.phase = g.Phase.CLAIM
	g.rivers = [[4],[13],[],[13]]
	g.offered = 13
	g.last_river_seat = 3
	state.stage = "play"
	state.events = [[],[],[],[]]
	var board := Board.new()
	board.room = _packet(state,1,1)
	root.add_child(board)
	board.set_process(false)
	g.resolve({0:{"kind":"chow","first":11}})
	check(state.move(0,{"op":"technique","value":g.hands[0].find(26),"extra":22}),"weave after ordinary chow")
	board.update_room(_packet(state,1,2))
	board._process(0.1)
	_expect(board.voice,"QL06","a separate skill does not suppress an ordinary chow")
	board._process(1.0)
	board._process(0.1)
	_expect(board.voice,"QL06","a lower priority cue cannot cut off a public call")
	_finish_line(board.voice)
	_expect(board.voice,"QL16","the next independent skill keeps its own line")
	board.free()

func _umbrella() -> void:
	var state := Hex.LocalState.new()
	var g := state.game
	g.characters = [3,4,3,1]
	g.multiplayer_names = Hex.NAMES
	g.rng.seed = 332
	g.start_hand()
	g.wildcard = 33
	g.hands[0] = [0,1,4,6,8,10,13,17,20,26,27,28,29,31]
	g.drawn = 29
	state.stage = "play"
	state.events = [[],[],[],[]]
	var board := Board.new()
	board.room = _packet(state,1,1)
	root.add_child(board)
	board.set_process(false)
	check(state.move(0,{"op":"technique","value":13,"tiles":[29]}),"hang the umbrella")
	board.update_room(_packet(state,1,2))
	board._process(0.1)
	_expect(board.voice,"","no tile name before the hanging cue")
	board._process(1.0)
	board._process(0.1)
	_expect(board.voice,"TY15","hang when the public mark appears")
	_finish_line(board.voice)
	board._process(1.0)
	state.events = [[],[],[],[]]
	g._draw(0)
	var packet := _packet(state,1,3)
	board.update_room(packet)
	board._process(0.1)
	board.update_room(packet)
	_expect(board.voice,"TY17","the next active draw opens the umbrella")
	var active: Dictionary = board.motion.queue.front()
	var resumed := Voice.new()
	root.add_child(resumed)
	resumed.update({},packet.game)
	resumed.step(active,true,false)
	_expect(resumed,"","no second opening on a later pickup after reconnect")
	resumed.free()
	board._process(1.0)
	state.events = [[],[],[],[]]
	check(g.discard(13),"use the guard")
	board.update_room(_packet(state,1,4))
	board._process(0.1)
	board._process(1.0)
	board._process(0.1)
	_expect(board.voice,"TY17","immediate shelter does not cut off the opening")
	_finish_line(board.voice)
	_expect(board.voice,"TY18","shelter replaces the protected throw")
	_finish_line(board.voice)
	board.voice.step(active,true,false)
	_expect(board.voice,"","one opening per hand")
	board.free()

func _chime() -> void:
	for outcome in ["hit","miss","claim","won","pass"]:
		var state := Hex.LocalState.new()
		var g := state.game
		g.rng.seed = 123
		g.multiplayer_names = Hex.NAMES
		g.characters = [5,5,5,2]
		g.start_hand()
		g.opening_draw = false
		g.wildcard = 33
		g.hands[0] = [0,1,2,6,7,8,12,14,19,20,21,27,27,17]
		g.drawn = 17
		state.stage = "play"
		check(state.move(0,{"op":"technique","value":3,"tiles":[17]}),"tie a bell")
		if outcome=="hit":
			# Two hits and one miss. Seat 1's recording wins the tie here.
			for seat in [1,2]:
				g.phase = g.Phase.DISCARD
				g.turn = seat
				var tile := 12 if seat==1 else 1
				g.hands[seat].append(tile)
				check(state.move(seat,{"op":"technique","value":3,"tiles":[tile]}),"multiple predictions")
		var offered := 29 if outcome=="miss" else 13
		g.phase = g.Phase.DISCARD
		g.turn = 3
		g.hands[3] = [0,1,2,3,4,5,6,7,8,18,18,22,22,offered]
		g.drawn = offered
		state.events = [[],[],[],[]]
		var board := Board.new()
		var viewer := 1 if outcome=="hit" else 0
		board.room = _packet(state,viewer,1)
		root.add_child(board)
		board.set_process(false)
		check(board.controls.get_node("Skill3").incoming.size()==(3 if outcome=="hit" else 1),"all public markers visible")
		check(g.discard(offered),"throw at the pending marks")
		if outcome=="won":
			g.resolve({0:{"kind":"win"}})
			state.advance()
		elif outcome in ["hit","miss"]:
			g.resolve({})
		var packet := _packet(state,viewer,2)
		board.update_room(packet)
		board._process(0.1)
		_expect(board.voice,"","no ordinary call ahead of a response")
		board._process(1.0)
		if outcome=="hit":
			check(board.motion.queue[0].quiet and not board.motion.queue[1].quiet and board.motion.queue[2].quiet,"prefer local hit and mute redundant predictions")
		while board.motion.kind()==Motion.Kind.TECHNIQUE:
			board._process(0.1)
			board.update_room(packet)
			if outcome in ["won","claim","pass"]:
				_expect(board.voice,"","no response over an undecided or won discard")
			board._process(1.0)
		if outcome=="miss":
			_expect(board.voice,"AM19","miss without bell")
		elif outcome in ["claim","pass"]:
			state.events = [[],[],[],[]]
			g.resolve({0:{"kind":"win"}} if outcome=="claim" else {})
			state.advance()
			board.update_room(_packet(state,viewer,3))
			board._process(0.1)
		if outcome in ["hit","pass"]:
			_expect(board.voice,"chime","glass bell precedes the hit line")
			_finish_line(board.voice)
			_expect(board.voice,"AM17","speak after chime")
		elif outcome in ["claim","won"]:
			_expect(board.voice,"AM22","ron takes priority even across a human decision")
			check(g.winning_score.details.get("回响")==6,"same winning tile scores the prediction")
		_finish_line(board.voice)
		_expect(board.voice,"","only one reaction to a throw")
		board.free()

func _priorities() -> void:
	var voice := Voice.new()
	root.add_child(voice)
	voice.announce_tiles(5,12,15)
	check(voice.remaining_seconds()>1.0,"paired reports reserve both takes")
	voice.say(5,"tie")
	_expect(voice,"AM15","skill supersedes both names")
	voice.say(2,"expire")
	_expect(voice,"AM15","no chatter during an active skill")
	voice.say(5,"listen")
	_expect(voice,"AM13","declarations outrank incidental speech")
	voice.say(5,"echo",false,Voice.BELL)
	voice.say(5,"win")
	voice.say(5,"pung")
	_expect(voice,"AM22","a win cancels active and waiting lower priorities")
	_finish_line(voice)
	_expect(voice,"","no stale bell after the win")
	var timeline := Board.Motion.new()
	timeline.show_meld(1,0,"碰",{"kind":"pung","tiles":[0,0,0]},Rect2())
	timeline.discard(4,Rect2(),Rect2(),false,false)
	timeline.queue[1].bot = true
	voice.say(5,"tie")
	var spoken := voice.remaining_seconds()
	timeline.pace_voice(spoken)
	check(timeline.queue[0].duration+timeline.queue[0].hold>=spoken,"bot lets a long line finish")
	timeline.pace_voice(20.0)
	check(timeline.queue[0].hold==2.5,"bounded reading time")
	timeline.queue[0].hold = 0.0
	timeline.queue[1].bot = false
	timeline.pace_voice(spoken)
	check(not timeline.queue[0].hold,"no delay for human input")
	timeline.marker_layer.free()
	timeline.free()
	voice.free()

func _outcome(number: int, winner: int, turn: int) -> Dictionary:
	return JSON.parse_string(JSON.stringify({
		"characters":[1,3,1,4],"seat":0,"number":number,"total_hands":5,
		"stage":"finished" if number==5 else "between","history":[{"winner":winner}],
		"settlement":{"turn":turn,"rob_kong":false,"score":{"details":{}}},
		"scores":[20,-20,10,-10]
	}))

func _wins(voice: Voice) -> void:
	var woven := _outcome(1,2,2)
	woven.settlement.score.details["杠上开花"] = 8
	voice.step({"kind":Motion.Kind.TECHNIQUE,"view":woven,"owner":2,"skill":"river_complement"},true,true)
	_expect(voice,"","immediate winning weave waits for the result")
	voice.result(woven)
	_expect(voice,"QL19","immediate weave has priority over kong win")
	voice.step({"kind":Motion.Kind.DRAW,"view":woven,"owner":2},true,false)
	voice.result(_outcome(2,2,2))
	_expect(voice,"QL20","later draw clears the weave")
	voice.result(_outcome(3,2,2))
	_expect(voice,"QL21","alternate self draw")
	voice.result(_outcome(4,2,1))
	_expect(voice,"QL22","another player won by discard")
	voice.result(_outcome(5,2,0))
	_expect(voice,"QL23","winner before payer, even for identical roles")
	_finish_line(voice)
	_expect(voice,"QL26","only this payer reacts")
	var rob := _outcome(1,2,0)
	rob.settlement.rob_kong = true
	voice.result(rob)
	_expect(voice,"QL24","robbed kong")
	_finish_line(voice)
	_expect(voice,"","no added kong or second call")
	var kong := _outcome(2,2,2)
	kong.settlement.score.details["杠上开花"] = 8
	voice.result(kong)
	_expect(voice,"QL25","kong win")
	voice.result(_outcome(3,-1,1))
	_expect(voice,"QL27","draw")
	voice.stop()
	voice.result(_outcome(3,-1,1))
	_expect(voice,"","refreshing a settlement is silent")

func _reveal(voice: Voice) -> void:
	for item in [[1,3,false,"YS17"],[2,0,false,"YS18"],[3,1,true,"YS19"]]:
		var view := _outcome(item[0],3,item[1])
		view.settlement.rob_kong = item[2]
		view.settlement.score.details["揭底"] = 8.0
		voice.result(view)
		_expect(voice,item[3],"rewarded prediction follows the actual win method")
		_finish_line(voice)
		if item[1]==0:
			_expect(voice,"QL26","only the payer reacts, after the reveal")
			_finish_line(voice)
		_expect(voice,"","no second ordinary win after a reveal")
	voice.result(_outcome(4,3,1))
	_expect(voice,"YS22","unrewarded win keeps the answer secret")
	voice.stop()

func _final_scores() -> void:
	for item in [[20,"QL28"],[10,"QL29"],[-4,"QL30"]]:
		var voice := Voice.new()
		root.add_child(voice)
		var view := _outcome(5,1,1)
		view.scores[0] = float(item[0])
		voice.update({},view)
		voice.result(view)
		voice.final_scores(view)
		_expect(voice,"","reopening a finished game")
		voice.free()
		voice = Voice.new()
		root.add_child(voice)
		voice.result(view)
		voice.final_scores(view)
		_expect(voice,"TY20","winning character speaks before the final score")
		_finish_line(voice)
		_expect(voice,item[1],"private final score")
		voice.stop()
		voice.final_scores(view)
		_expect(voice,"","no second commentary on re-layout")
		voice.free()

# Optional real-time test. Read Godot's audio bus, not a microphone or the OS.
func _mix() -> void:
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 0.5
	AudioServer.add_bus_effect(0,capture)
	var voice := Voice.new()
	root.add_child(voice)
	for id in Voice.BANKS:
		var bank: Dictionary = Voice.BANKS[id]
		for cue in bank.lines:
			for take in bank.lines[cue]:
				capture.clear_buffer()
				voice.say(id,cue)
				_expect(voice,bank.prefix+take[0],"mix the expected take")
				var peak := 0.0
				var deadline := Time.get_ticks_msec()+7500
				while voice.player.playing and Time.get_ticks_msec()<deadline:
					await process_frame
					for frame in capture.get_buffer(capture.get_frames_available()):
						peak = maxf(peak,absf(frame.x))
				print("%s%s  peak %.1f dB"%[bank.prefix,take[0],linear_to_db(peak)])
				check(not voice.player.playing and peak>0.05 and peak<1.0,"complete audible take "+bank.prefix+take[0])
	voice.free()
	AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
