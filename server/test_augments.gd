extends SceneTree

const MatchState = preload("match.gd")
const Round = preload("res://game/round.gd")
const Cards = preload("res://game/augments.gd")
const Board = preload("res://ui/online_board.gd")
const WAITING := [1,2,9,10,11,18,19,20,27,27,27,31,31]
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", label)

func _initialize() -> void:
	call_deferred("_run")

func _check_item_move() -> void:
	var state := MatchState.new()
	state.stage = "play"
	var g := state.game
	g.turn = 2
	g.phase = Round.Phase.DISCARD
	g.powers[2].augment = Cards.Id.COPY
	g.hands[2] = [3, 4, 32]
	g.wildcard = 32
	var command := {"op":"item","value":0,"extra":1}
	check(not state.move(0, command), "only active seat can use item")
	check(state.move(2, command) and g.hands[2] == [4, 4, 32], "server applies item once")
	var restored := MatchState.new()
	restored.restore(state.save())
	check(restored.view(2).item_wait == 6 and not restored.move(2, command), "item cooldown survives reconnect")

func _check_motion() -> void:
	var state := MatchState.new()
	state.start(["甲","乙","丙","丁"])
	var seat := 2
	var board := Board.new()
	board.room = {"rev":1,"code":"TEST","members":[{"name":"甲"},{"name":"乙"},{"name":"丙"},{"name":"丁"}],
		"game":state.view(seat)}
	root.add_child(board)
	state.offers = [[Cards.Id.SOLO],[Cards.Id.HEROIC],[Cards.Id.DRAGONS],[Cards.Id.FORGE]]
	for i in range(4):
		state.move(i,{"op":"pick","value":state.offers[i][0]})
	var tile: int = state.game.hands[0][0]
	state.move(0,{"op":"discard","value":tile})
	for e in state.events[seat]:
		e.rev = 2
		check(e.board.revealed == [[],[],[],[]],"animation snapshot hides opponents' hands")
		if e.kind == "draw":
			check(not e.has("tiles"), "opponent draw is face down")
	for e in state.events[0]:
		if e.kind == "augment":
			check(e.before.is_empty() and e.after.is_empty(),"opponent gift faces are private")
	var room: Dictionary = board.room.duplicate(true)
	room.game = JSON.parse_string(JSON.stringify(state.view(seat)))
	room.rev = 2
	board.update_room(room)
	check(board.motion.kind() == Board.Motion.Kind.DEAL and board.motion.queue[0].dealer == 2,"deal uses viewer-relative seats")
	board.update_room(room)
	board._process(3)
	check(board.motion.kind() == Board.Motion.Kind.AUGMENT and board.motion.queue[0].after.size() == 4,"nonzero seat sees own opening gifts")
	board._process(3)
	check(board.motion.kind() == Board.Motion.Kind.DRAW and board.motion.queue[0].values.is_empty(),"hidden draw animates")
	board._process(3)
	check(board.motion.kind() == Board.Motion.Kind.DISCARD,"batched discard follows pickup")
	board._process(3)
	check(board.motion.kind() == Board.Motion.Kind.IDLE and board.g == room.game,"one playback per revision ends at authoritative view")
	board.free()

func _check_bench_controls() -> void:
	var state := MatchState.new()
	state.stage = "play"
	var g := state.game
	g.powers[2].augment = Cards.Id.PANDORA
	g.turn = 2
	g.phase = Round.Phase.DISCARD
	g.hands[2] = [3,3,9]
	g.wildcard = 33
	var board := Board.new()
	board.room = {"rev":1,"code":"TEST","members":[{"name":"甲"},{"name":"乙"},{"name":"丙"},{"name":"丁"}],
		"game":JSON.parse_string(JSON.stringify(state.view(2)))}
	root.add_child(board)
	check(board._bench_enabled(),"JSON discard phase accepts bench input")
	var commands := []
	board.play.connect(func(action): commands.append(action))
	board.bench_click(0)
	board.hand_click(0,false)
	check(commands.size()==1 and state.move(2,commands[0]),"bench selection sends a legal seat-specific move")
	var updated := board.room.duplicate(true)
	updated.rev = 2
	updated.game = JSON.parse_string(JSON.stringify(state.view(2)))
	board.update_room(updated)
	check(board._hand_order(board.g).size()==2 and board.g.bench[0]==3,"staged copy is shown only in the bench")
	g._roll_bench(2)
	var event: Dictionary = state.events[2].back()
	check(event.kind=="augment" and event.before==[3] and event.after==[g.powers[2].bench[0]] and event.after!=event.before,"owner sees actual bench rotation")
	check(event.board.bench == g.powers[2].bench and state.events[0].back().after.is_empty(),"bench playback is private")
	board.free()

func _run() -> void:
	_check_motion()
	_check_bench_controls()
	_check_item_move()
	_check_oracle()
	var state := MatchState.new()
	state.stage = "play"
	var g := state.game
	g.hands = [[0],[1],[2],[3]]
	g.powers[1].augment = Cards.Id.OPEN_HAND
	g.powers[2].augment = Cards.Id.STARGAZE
	g.wall = [9,34,2,8,2,4]
	g.wildcard = 33
	g._draw(2)
	for viewer in range(4):
		var v := state.view(viewer)
		check(v.preview == ([4,2,8,2,34] if viewer == 2 else []), "only active stargazer receives wall preview")
		for owner in range(4):
			var visible := (viewer == 1 or owner == 1) and viewer != owner
			check(v.revealed[owner] == (g.hands[owner] if visible else []), "open-hand visibility is bilateral")
	check(not state.move(1,{"op":"stargaze","tiles":[0,1,2,3,4]}), "cannot reorder someone else's wall")
	var saved := state.save()
	state = MatchState.new()
	state.restore(saved)
	g = state.game
	check(state.move(2,{"op":"stargaze","tiles":[4,1,2,3,0]}) and g.drawn == 9 and g.flowers[2] == [34], "reconnect and reorder including flower")

	g.augment = Cards.Id.HEROIC
	g.powers[1].augment = Cards.Id.NONE
	g.hands = [WAITING.duplicate(), [0,0], WAITING.duplicate(), []]
	g.wall = [22,3,0]
	g._draw(0)
	var mine := state.view(0)
	check(mine.win and mine.pair == [0,3] and state.view(1).pair.is_empty(), "only holder sees independent draw candidates")
	var board := Board.new()
	var json_view: Dictionary = JSON.parse_string(JSON.stringify(mine))
	board.room = {"rev":1,"code":"TEST","members":[{"name":"A"},{"name":"B"},{"name":"C"},{"name":"D"}],"game":json_view}
	root.add_child(board)
	var shown := board.controls.get_children().filter(func(n): return n is Board.HandTile)
	check(shown.size() == 15 and shown[-2].tile == 0 and shown[-1].tile == 3, "online board puts both draws on the right")
	var original := json_view.duplicate(true)
	for pair in [[33,3], [0,33], [33,33], [3,3]]:
		board.g.hand = WAITING + pair
		board.g.hand.sort()
		board.g.pair = pair
		board.g.drawn = pair[1]
		board.refresh()
		shown = board.controls.get_children().filter(func(n): return n is Board.HandTile)
		check([shown[-2].tile, shown[-1].tile] == pair, "wild and duplicate drawn faces keep their physical slots")
	board.g = original
	board.refresh()
	board.choose_win(-1)
	await process_frame
	check(board.picking_win and not board.win_options().is_empty(), "online picker accepts wire-format score options")
	board.queue_free()
	var back := MatchState.new()
	back.restore(state.save())
	var chosen: int = mine.options.map(func(o): return o.winning_face).find(0)
	check(chosen >= 0 and back.move(0,{"op":"win","value":chosen}) and back.game.winning_tile == 0, "restored double draw settles selected win")
	check(not state.move(0,{"op":"discard","value":0}) and state.move(0,{"op":"discard_pair","tiles":[0,3]}), "server requires whole pair")
	var a := state.view(1)
	var b := state.view(2)
	var pung: int = a.claims.find({"kind":"pung","tile":0})
	var win: int = b.claims.find({"kind":"win","tile":3})
	check(pung >= 0 and win >= 0 and b.claim_options.has(str(win)), "claim indices identify the right offered tile")
	check(state.move(1,{"op":"claim","value":pung}), "first reply is recorded")
	state.advance()
	check(g.phase == Round.Phase.CLAIM and state.view(1).claims.is_empty(), "earlier pung waits for other responses")
	back.restore(state.save())
	check(back.move(2,{"op":"claim","value":win}), "reconnected second player can select second discard")
	back.advance()
	check(back.game.winner == 2 and back.game.winning_tile == 3 and back.game.rivers[0] == [0], "pending pair and replies survive checkpoint")

	# Claim the second face using a particular wildcard division sent over the wire.
	g.hands[2] = WAITING.duplicate()
	g.hands[2][2] = g.wildcard
	b = state.view(2)
	win = b.claims.find({"kind":"win","tile":3})
	var options: Array = b.claim_options[str(win)]
	check(not options.is_empty(), "only the chosen discard supplies this list of divisions")
	if not options.is_empty():
		check(not state.move(2,{"op":"claim","value":win,"extra":options.size()}), "invalid division leaves the response pending")
		var last := options.size() - 1
		check(state.move(2,{"op":"claim","value":win,"extra":last}), "player may choose a particular wildcard division")
		state.advance()
		check(g.winner == 2 and g.winning_tile == 3 and g.winning_score == options[last], "server settles exact division for second tile")

	var old: Array = Marshalls.base64_to_variant(saved)
	for key in ["double_draws","supplement_for_pair","offered_pair"]:
		old[0].erase(key)
	for power in old[0].powers:
		power.erase("bonus")
	var migrated := MatchState.new()
	migrated.restore(Marshalls.variant_to_base64(old))
	check(migrated.view(0).bonus == 0 and migrated.game.double_draws.is_empty(), "old checkpoints initialize new fields")
	var guided := MatchState.new()
	guided.stage = "play"
	guided.game.rng.seed = 417
	guided.game.powers[1].augment = Cards.Id.GUIDED_DRAW
	guided.game.start_hand()
	guided.game.discard(guided.game.bot_discard())
	var checkpoint := guided.save()
	var replay := MatchState.new()
	replay.restore(checkpoint)
	guided.game.resolve({})
	replay.game.resolve({})
	check(guided.game.turn == 1 and guided.game.last_guided_pool >= 0, "guided draw belongs to the next seat")
	check(guided.game.drawn == replay.game.drawn and guided.game.wall == replay.game.wall, "restoring a guided draw reproduces the physical wall")
	check(guided.view(0).preview.is_empty(), "guided wall choices stay private")
	print("Online augment visibility, actions, picker and checkpoints: %d failures." % failures)
	quit(1 if failures else 0)

func _check_oracle() -> void:
	var match_state := MatchState.new()
	match_state.stage = "play"
	var g := match_state.game
	g.rng.seed = 13
	g.augment = Cards.Id.ORACLE
	g.start_hand()
	var own := match_state.view(0)
	check(not own.recommended.is_empty() and match_state.view(1).recommended.is_empty(),"only the acting oracle receives hints")
	var replay := MatchState.new()
	replay.restore(match_state.save())
	check(replay.view(0).recommended == own.recommended,"oracle recommendations survive reconnect")
	var board := Board.new()
	board.room = {"rev":1,"code":"TEST","members":[{"name":"A"},{"name":"B"},{"name":"C"},{"name":"D"}],
		"game":JSON.parse_string(JSON.stringify(own))}
	root.add_child(board)
	var marked := []
	for b in board.controls.get_children():
		if b is Board.HandTile and b.recommended:
			marked.append(b.tile)
	for tile in own.recommended:
		check(marked.count(tile)==g.hands[0].count(tile),"JSON client marks every suggested copy")
	board.free()
