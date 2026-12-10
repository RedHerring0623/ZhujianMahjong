extends SceneTree

# Drive the normal table, then feed the observer's JSON events from that very round
# to the online board. Comparing independent inputs catches batching/visibility drift.
const MatchState = preload("match.gd")
const Table = preload("res://table.tscn")
const Board = preload("res://ui/online_board.gd")
const HandTile = preload("res://ui/hand_tile.gd")
const Round = preload("res://game/round.gd")
const Motion = preload("res://ui/table_playback.gd")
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
	var baseline := snapshot(local)
	check(baseline == snapshot(net),"same midgame and playable hand")
	local._discard(local.controls.get_children().filter(func(c): return c is HandTile).back())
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
		var before := snapshot(net)
		net.update_room(batch)
		check(before == snapshot(net),"duplicate poll preserves step %d" % i)
		var actual := sample_event(net)
		check(actual == steps[i],"visible tiles, buttons and marker match at step %d\n%s\n%s" % [i,steps[i],actual])
	check(snapshot(net) == settled,"controls unlock on the same settled hand")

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
		check(event.get("pung",{}).get("rect",Rect2()) == source and board.motion.active_seat() == 2,"pung starts at the actual supplier's tile")
		board._process(0.5)
		if board == net:
			board.update_room(claim)
		check(board.motion.active_seat() == 2 and is_equal_approx(board.motion.elapsed,0.5),"supplier stays active during flight; poll does not rewind")
		board._process(0.16)
		check(board.motion.active_seat() == 0 and not board.motion.actions_ready(),"compass switches at the join before input opens")
		board._process(1)
	check(snapshot(local) == snapshot(net) and snapshot(net).ready,"pung settles and hands control to claimant")
	var first := Motion.Pung.origin([4,7,4,5],[4,7,5],4,1)
	check(first.get("index",-1) == 2 and first.get("rect",Rect2()) == local.Layout.river_slot(1,2,4),"claim the earlier tile of a double throw, including repeated faces")
	check(Motion.Pung.origin([1,2],[3],1,1).is_empty(),"incomplete river history never draws a guessed source")

	net.free()
	local.free()
	print("Local / JSON playback parity: %d failures." % failures)
	quit(1 if failures else 0)
