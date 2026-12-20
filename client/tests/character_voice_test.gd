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
	_local_match()
	_weave_win()
	_actions(voice)
	_wins(voice)
	_final_scores()
	voice.free()
	if OS.get_cmdline_user_args().has("--mix"):
		await _mix()
	# Let the mixer release its last playback before closing the test process.
	await create_timer(1.0).timeout
	print("Character voice: %d failures."%failures)
	quit(int(failures>0))

func _resources(voice: Voice) -> void:
	var remaining := []
	for i in range(1,31):
		remaining.append("%02d"%i)
	for takes in Voice.BANKS[1].lines.values():
		for take in takes:
			var path := Voice.path_for("QL",take[0])
			var clip := load(path) as AudioStreamMP3
			check(clip!=null and not clip.loop and clip.get_length()>take[1]+0.35,"usable non-looping recording "+path)
			check(remaining.has(take[0]),"unique take "+take[0])
			remaining.erase(take[0])
	check(remaining.is_empty(),"every recording has a cue")
	for id in [0,2,3,4]:
		voice.preview(id)
	_expect(voice,"","no character or missing recording")

func _local_match() -> void:
	var db := Store.new(":memory:")
	var session := Hex.new(db)
	check(db.set_preferred_character(1) and session.load_room() and session.enter(true),"start as the weaver")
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
		_expect(board.voice,"QL16","winning does not cut off a spoken skill")
		_finish_line(board.voice)
		_expect(board.voice,"QL19","weave win replaces ordinary self draw")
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
	voice.stop()
	voice.step(e,false,false)
	_expect(voice,"","skipped motion is quiet")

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
	for cue in Voice.BANKS[1].lines:
		for take in Voice.BANKS[1].lines[cue]:
			capture.clear_buffer()
			voice.say(1,cue)
			var peak := 0.0
			var deadline := Time.get_ticks_msec()+7500
			while voice.player.playing and Time.get_ticks_msec()<deadline:
				await process_frame
				for frame in capture.get_buffer(capture.get_frames_available()):
					peak = maxf(peak,absf(frame.x))
			print("QL%s  peak %.1f dB"%[take[0],linear_to_db(peak)])
			check(not voice.player.playing and peak>0.05 and peak<1.0,"complete audible take "+take[0])
	voice.free()
	AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
