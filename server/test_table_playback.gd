extends SceneTree

# Drive the normal table, then feed the observer's JSON events from that very round
# to the online board. Comparing independent inputs catches batching/visibility drift.
const MatchState = preload("match.gd")
const Table = preload("res://table.tscn")
const Board = preload("res://ui/online_board.gd")
const HandTile = preload("res://ui/hand_tile.gd")
const Round = preload("res://game/round.gd")
const Motion = preload("res://ui/table_playback.gd")
const Phone = preload("res://ui/phone.gd")
const MEMBERS := [{"name":"我"},{"name":"右家"},{"name":"对家"},{"name":"左家"}]
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)

func packet(state, rev: int) -> Dictionary:
	for event in state.events[0]:
		event.rev = rev
	return JSON.parse_string(JSON.stringify({"code":"TEST","rev":rev,"members":MEMBERS,"game":state.view(0)}))

func snapshot(board) -> Dictionary:
	var motion: Motion = board.motion
	var shown := motion.shown
	var hand := []
	var buttons := []
	for control in board.controls.find_children("*","BaseButton",true,false):
		if control is HandTile:
			hand.append([control.tile,not control.disabled])
		elif control.text in ["过","碰","听牌","自摸胡牌"] and not control.disabled:
			buttons.append(control.text)
	buttons.sort()
	var event: Dictionary = {} if motion.actions_ready() else motion.queue[0]
	return {"kind":motion.kind(),"actor":int(shown.actor),"wall":int(shown.wall),"hand":hand,
		"counts":PackedInt32Array(shown.counts),"rivers":shown.rivers.map(func(row): return PackedInt32Array(row)),
		"marker":motion.marker,"buttons":buttons,"ready":motion.actions_ready(),
		"draw_faces":PackedInt32Array(event.get("values",[])),"throw":int(event.get("tile",-1))}

func sample_event(board) -> Array:
	var counter := []
	counter.append(snapshot(board))
	board._process(0.43)
	counter.append(snapshot(board))
	board._process(2)
	return counter

func _run() -> void:
	var state := MatchState.new()
	state.stage = "play"
	var local = Table.instantiate()
	root.add_child(local)
	local.set_process(false)
	local.game = state.game
	local._connect_round(state.game)
	var game: Round = state.game
	if "--hard" in OS.get_cmdline_user_args():
		game.bot_levels.fill(Round.Difficulty.HARD)
	game.rng.seed = 219
	local._new_hand()
	for i in range(56):
		if not game.discard(game.drawn):
			printerr("could not reach midgame")
			quit(1)
			return
		game.resolve({})
	local.motion.reset()
	local._refresh()
	state.events[0].clear()

	var net := Board.new()
	net.room = packet(state,1)
	root.add_child(net)
	net.set_process(false)
	var starting_room := net.room
	if game.hard_bot(1):
		net.room.members[1] = {"name":"人机 1","is_bot":1.0}
		check(net._seat_title(1).contains("困难"),"show the difficulty after JSON decoding")
		net.room.members[1] = {"name":"人机 1","is_bot":0.0}
		check(net._seat_title(1).contains("人机"),"a human member keeps their name")
		net.room.members[1] = MEMBERS[1].duplicate()
	var baseline := snapshot(local)
	check(baseline == snapshot(net),"same midgame and playable hand")
	var draw: HandTile = local.controls.get_children().filter(func(c): return c is HandTile).back()
	if Phone.active:
		var submitted := []
		net.play.connect(func(action): submitted.append(action))
		var remote: HandTile = net.controls.get_children().filter(func(c): return c is HandTile).back()
		draw.pressed.emit()
		remote.pressed.emit()
		net.update_room(packet(state,1))
		check(draw.armed and remote.armed and submitted.is_empty() and game.turn==0,"tap selects a copy across a duplicate JSON poll")
		remote.pressed.emit()
		check(submitted.size()==1 and submitted[0].op=="discard" and submitted[0].value==draw.tile,"second tap submits one discard")
	draw.pressed.emit()
	var first_throw := packet(state,2)
	var steps := []
	for i in range(70):
		if not local.motion.actions_ready():
			steps.append(sample_event(local))
		elif game.turn == 0 and game.phase == Round.Phase.DISCARD:
			break
		elif game.phase == Round.Phase.CLAIM and not local.local_claims.is_empty():
			local._resolve({})
		else:
			local._process(1)
	var settled := snapshot(local)
	check(steps.size() == 8 and game.drawn == 26 and settled.ready,"four throws and four pickups return to player")
	var batch := packet(state,2)
	net.update_room(batch)
	for i in range(steps.size()):
		check(not net.motion.actions_ready(),"queued step %d" % i)
		check(not net.has_action(),"replay prompt does not read live claims at step %d" % i)
		var before := snapshot(net)
		net.update_room(batch)
		check(before == snapshot(net),"duplicate poll preserves step %d" % i)
		var actual := sample_event(net)
		check(actual == steps[i],"visible tiles, buttons and marker match at step %d\n%s\n%s" % [i,steps[i],actual])
	check(snapshot(net) == settled,"controls unlock on the same settled hand")
	check(net.has_action(),"action prompt lights when the drawn tile arrives")

	# Another revision can arrive during the first throw. It must append once,
	# without switching to the latest hand or resetting the in-flight tile.
	var split := Board.new()
	split.room = starting_room
	root.add_child(split)
	split.set_process(false)
	split.update_room(first_throw)
	split._process(0.2)
	var partial := snapshot(split)
	var tail := batch.duplicate(true)
	tail.rev = 3
	for i in range(1,tail.game.events.size()):
		tail.game.events[i].rev = 3
	split.update_room(tail)
	split.update_room(tail)
	check(snapshot(split) == partial and split.motion.elapsed == 0.2 and split.motion.queue.size() == steps.size(),"new and duplicate revisions preserve the in-flight tile")
	for i in range(steps.size()):
		split._process(2)
	check(snapshot(split) == settled,"split delivery ends at the same decision")
	split.free()
	var resumed := Board.new()
	resumed.room = tail
	root.add_child(resumed)
	check(snapshot(resumed) == settled,"reconnect uses the latest decision without replaying old tiles")
	resumed.free()

	# On a pending claim, both boards expose the response buttons only after landing.
	local.motion.reset()
	game.turn = 2
	game.phase = Round.Phase.DISCARD
	game.hands = [[4,4,8,10,11,13,15,20,21,22,26,28,33],[],[4],[]]
	game.drawn = -1
	state.events[0].clear()
	local._refresh()
	net.update_room(packet(state,3))
	local._play_discard(4,local.Layout.back_slot(2,0,1))
	net.update_room(packet(state,4))
	check(sample_event(local) == sample_event(net),"pending claim matches through flight and landing")
	check(snapshot(local) == snapshot(net) and snapshot(net).buttons.has("碰"),"pung and pass unlock together")

	state.events[0].clear()
	local._resolve({"kind":"pung"})
	var claim := packet(state,5)
	net.update_room(claim)
	var source: Rect2 = local.Layout.river_slot(2,game.rivers[2].size(),game.rivers[2].size()+1)
	for board in [local,net]:
		var event: Dictionary = board.motion.queue[0]
		check(event.get("claim",{}).get("rect",Rect2()) == source and board.motion.active_seat() == 2,"pung starts at the actual supplier's tile")
		board._process(0.5)
		if board == net:
			board.update_room(claim)
		check(board.motion.active_seat() == 2 and is_equal_approx(board.motion.elapsed,0.5),"supplier stays active during flight; poll does not rewind")
		board._process(0.16)
		check(board.motion.active_seat() == 0 and not board.motion.actions_ready(),"compass switches at the join before input opens")
		board._process(1)
	check(snapshot(local) == snapshot(net) and snapshot(net).ready,"pung settles and hands control to claimant")
	var first := Motion.Meld.origin([4,7,4,5],[4,7,5],4,1)
	check(first.get("index",-1) == 2 and first.get("rect",Rect2()) == local.Layout.river_slot(1,2,4),"claim the earlier tile of a double throw, including repeated faces")
	check(Motion.Meld.origin([1,2],[3],1,1).is_empty(),"incomplete river history never draws a guessed source")

	net.free()
	local.free()
	_check_character_calls()
	for member in range(3):
		var src := Motion.Meld.claim_origin([4,2+member,7],[4,7],[2,3,4],"chow",3)
		check(src.get("member",-1) == member and src.index == 1,"double throw lands in matching chow slot")
	for style in ["chow","kong","concealed","added"]:
		_check_meld(style)
	_check_win_cinematics()
	_check_combined_limit()
	_check_claim_anchor()
	# Let the audio mixer retire stopped film cues before shutting down the tree.
	await create_timer(0.35).timeout
	print("Local / JSON playback parity: %d failures." % failures)
	quit(1 if failures else 0)

func _check_character_calls() -> void:
	# A single referee reply includes four throws and the next human pickup.
	# Decode both sides of the request as JSON, as the HTTP service does.
	var state := MatchState.new()
	state.stage = "play"
	var game := state.game
	game.multiplayer_names = MEMBERS.map(func(member): return member.name)
	game.characters = [5,3,4,2]
	game.rng.seed = 16
	game.start_hand()
	state.events = [[],[],[],[]]
	var board := Board.new()
	board.room = packet(state,1)
	root.add_child(board)
	board.set_process(false)
	var cmd := {"state":state.save(),"seat":0,"action":{"op":"discard","value":game.drawn},"bots":[1,2,3]}
	var reply := MatchState.new().process_command(JSON.parse_string(JSON.stringify(cmd)))
	var view: Dictionary = JSON.parse_string(JSON.stringify(reply.views[0]))
	for event in view.events:
		event.rev = 2.0
	var members := MEMBERS.duplicate(true)
	for i in range(1,4): members[i].is_bot = 1.0
	var room := {"code":"TEST","rev":2,"members":members,"game":view}
	board.update_room(room)
	for step in board.motion.queue:
		if step.kind==Motion.Kind.DRAW:
			check(step.hold==(0.42 if step.owner else 0.0),"thinking beat on bot pickups only")
		elif step.kind==Motion.Kind.DISCARD:
			check(step.hold==(0.39 if step.owner else Motion.DISCARD_HOLD),"longer reading beat for bots")
	check(view.events.size()==8 and view.turn==0 and view.drawn==4,"one player and three bots return to the human draw")
	for expected in ["AMP02","","TYP09","","YSP02","","XMP09",""]:
		# A long frame crossing the landing still leaves the tile visible.
		board._process(0.55 if expected=="AMP02" else 0.1)
		board.update_room(room.duplicate(true))
		var player: AudioStreamPlayer = board.voice.player
		var playing := player.stream.resource_path.get_file().get_basename() if player and player.playing else ""
		check(playing==expected,"only the current public throw speaks: expected "+expected+" got "+playing)
		if player and player.playing:
			player.stop()
			player.finished.emit()
			check(not player.playing,"a repeated JSON revision never queues another call")
		board._process(1.0)
	check(board.motion.actions_ready() and board.g.drawn==4,"calls do not delay the next decision")
	board.free()
	var resumed := Board.new()
	resumed.room = room
	root.add_child(resumed)
	check(resumed.motion.actions_ready() and not resumed.voice.player,"no old discard calls on reconnect")
	resumed.free()

func _check_meld(style: String) -> void:
	var state := MatchState.new()
	state.stage = "play"
	var local = Table.instantiate()
	root.add_child(local)
	local.set_process(false)
	var g := state.game
	local.game = g
	local._connect_round(g)
	g.rng.seed = 105
	local._new_hand()
	local.motion.reset()
	g.hands = [[2,3,5,6,8,11,12,13,18,19,28,30,33],[],[],[4]]
	g.turn = 3
	g.phase = Round.Phase.DISCARD
	g.drawn = 4
	g.wildcard = 32
	g.wall = [20,21,22]
	if style == "kong": g.hands[0] = [4,4,4,5,6,8,11,12,13,18,19,28,33]
	if style == "concealed": g.hands[3] = [4,4,4,4,7]
	if style == "added": g.melds[3] = [{"kind":"pung","tiles":[4,4,4]}]
	state.events[0].clear()
	local._refresh()
	var net := Board.new()
	net.room = packet(state,1)
	root.add_child(net)
	net.set_process(false)
	if style in ["chow","kong"]:
		local._play_discard(4,local.Layout.back_slot(3,0,1))
		local._process(1)
		g.resolve({0:{"kind":"chow","first":2} if style == "chow" else {"kind":"kong"}})
	else:
		check(g.declare_kong({"kind":style,"tile":4}),"legal "+style)
		if style == "added":
			check(g.rob_kong and local.motion.actions_ready() and state.events[0].is_empty(),"wait for rob-kong decisions")
			g.resolve({})
	local._refresh()
	var batch := packet(state,2)
	net.update_room(batch)
	if style in ["chow","kong"]: net._process(1)
	for board in [local,net]:
		if board.motion.kind() != Motion.Kind.MELD:
			check(false,"missing "+style); continue
		var e: Dictionary = board.motion.queue[0]
		check(e.meld_kind == style and not board.motion.actions_ready(),style+" occupies its own playback step")
		if style in ["chow","kong"]:
			check(e.claim.member == (2 if style == "chow" else 3) and e.claim.seat == 3,"public tile flies to correct member")
		elif style == "added":
			check(not e.has("claim") and e.has("old_slot") and e.view.counts[3] == 0,"fourth copy leaves hand and upgrades original pung")
		else:
			check(not e.has("claim") and e.concealed and e.view.revealed[3].is_empty(),"concealed kong never reads an opponent hand")
		board._process(0.4)
		if board == net: board.update_room(batch)
		check(is_equal_approx(board.motion.elapsed,0.4),"poll preserves "+style)
		board._process(1)
		if style != "chow":
			check(board.motion.kind() == Motion.Kind.DRAW,"supplement waits for "+style)
			board._process(1)
	check(snapshot(local) == snapshot(net) and local.motion.actions_ready(),"same settled table after "+style)
	net.free()
	local.free()

func _check_win_cinematics() -> void:
	var state := MatchState.new()
	state.stage = "play"
	var game := state.game
	game.start_hand()
	game.turn = 0
	game.phase = Round.Phase.DISCARD
	game.wildcard = 33
	game.drawn = 6
	game.hands[0] = [0,0,1,1,2,2,3,3,4,4,5,5,6,6]
	check(game.self_win(), "seven shifted pairs fixture wins")
	state.advance()
	var room := packet(state,1)
	var board := Board.new()
	board.room = room
	root.add_child(board)
	board.set_process(false)
	var result = board.settlement
	check(result.intro.visible and result.game.winning_tile == 6, "JSON result supplies the winning tile")
	var intro = result.intro
	var anchor: Vector2 = intro.landing_slot.get_center()
	check(intro.tile_position(0) != anchor and intro.tile_position(intro.LAND).is_equal_approx(anchor), "self draw travels from hand to its own river")
	check(intro.tile_position(intro.LIFT).is_equal_approx(anchor), "tile remains at landing through beam ignition")
	var airborne: Vector2 = intro.tile_position(intro.LIFT + 0.5)
	check(is_equal_approx(airborne.x,anchor.x) and airborne.y < anchor.y, "physical tile ascends above the same slot")
	var index: int = result.names.find("连七对")
	check(index >= 0 and result.opening_fans == PackedStringArray(["连七对"]), "88-fan pattern replaces the standard opening")
	check(not result.has_feature("连七对") and not result.has_feature("七对"), "opening and absorbed fan do not replay in breakdown")
	board._process(result.intro.FILM_AT + 0.5)
	var film = result.intro.player.stream
	board.update_room(room)
	check(result.intro.film_index == 0 and film != null and result.intro.player.stream == film and board.settlement == result, "duplicate poll retains full-screen film")
	result.finish()
	check(result.finished() and result.intro.player.stream == null and not result.intro.visible and not result.feature.visible, "skip goes directly to the fan breakdown")
	board.free()

func _check_combined_limit() -> void:
	var state := MatchState.new()
	state.stage = "play"
	var game := state.game
	game.start_hand()
	game.turn = 0
	game.phase = Round.Phase.DISCARD
	game.wildcard = 0
	game.drawn = 33
	game.hands[0] = [33,33]
	for wind in range(27,31):
		game.melds[0].append({"kind":"kong","tiles":[wind,wind,wind,wind]})
	check(game.self_win(), "four wind kongs win")
	state.advance()
	var board := Board.new()
	board.room = packet(state,1)
	root.add_child(board)
	board.set_process(false)
	var result = board.settlement
	var intro = result.intro
	check(result.opening_fans == PackedStringArray(["大四喜","四杠"]), "both scored limits own a film")
	if result.opening_fans.size() == 2:
		board._process(intro.FILM_AT + 0.25)
		var first = intro.player.stream
		board._process(intro.FILM_TIME)
		check(intro.film_index == 1 and intro.player.stream != first, "second film follows without repeating ascent")
		check(intro.groups.size() == 6 and intro.groups[5] == [33], "full reveal includes four kongs, concealed tile and winning copy")
		board._process(result.first_fan - result.elapsed + 0.1)
		check(not intro.visible and result.fan_scroll.visible, "natural finish returns to the fan breakdown")
	board.free()

func _check_claim_anchor() -> void:
	var state := MatchState.new()
	state.stage = "play"
	var game := state.game
	game.start_hand()
	game.wildcard = 33
	game.turn = 3
	game.hands[0] = [0,0,1,1,2,2,3,3,4,4,5,5,6]
	game.rivers[3] = [6,1,8,20,6,7]
	game.offered_pair = [6,7]
	game.offered = 6
	game.phase = Round.Phase.CLAIM
	game.resolve({0:{"kind":"win","tile":6}})
	check(game.winning_river_index == 4 and game.rivers[3] == [6,1,8,20,7], "first of two discards retains original slot")
	state.advance()
	var restored := MatchState.new()
	restored.restore(state.save())
	var room := packet(restored,2)
	room.game = JSON.parse_string(JSON.stringify(restored.view(1)))
	var board := Board.new()
	board.room = room
	root.add_child(board)
	board.set_process(false)
	var intro = board.settlement.intro
	var anchor: Vector2 = preload("res://ui/table_layout.gd").river_slot(2,4,6).get_center()
	check(intro.tile_position(0).is_equal_approx(anchor) and intro.tile_position(intro.LIFT).is_equal_approx(anchor), "reconnected seat sees discard shake and launch in the original slot")
	board.settlement.finish()
	board.free()
