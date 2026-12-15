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

	g.powers[1].augment = Cards.Id.CHEF
	g.powers[1].item_wait = -1
	g.augment_pools[2] = [Cards.Id.COPY,Cards.Id.CHEF]
	g.powers[2].item_waits[Cards.Id.CHEF] = -1
	restored.restore(state.save())
	check(restored.game.item_wait(1,Cards.Id.CHEF) == 4 and restored.game.item_wait(2,Cards.Id.CHEF) == 4,"used legacy spatulas recharge for both primary and additional cards")

func _check_online_draft_layout() -> void:
	var state := MatchState.new()
	state.start(["甲","乙","丙","丁"])
	for seat in range(1, 4):
		state.move(seat, {"op":"pick", "value":state.offers[seat][0]})
	var online := preload("res://online.tscn").instantiate()
	root.add_child(online)
	online.data = JSON.parse_string(JSON.stringify({"room":{"rev":4, "code":"TEST", "game":state.view(0)}}))
	online.render()
	var panel: Board.CardPanel = online.board.draft_panel
	var choices := panel.get_children().filter(func(node): return node is Board.CardPanel.Choice)
	check(panel.size == online.size and panel.size.x > 0, "draft fills the online scene")
	for i in range(choices.size()):
		var face: Rect2 = choices[i].get_rect()
		check(face.size.y > face.size.x, "each draft card is portrait")
		check(face.get_center().y == panel.size.y / 2, "cards share the screen's vertical center")
		if i > 0:
			check(face.position.x > choices[i-1].get_rect().end.x, "offers run from left to right")
		check(Rect2(Vector2.ZERO, panel.size).encloses(face), "entire offer is visible on entering the room")
	check(choices[1].get_rect().get_center().x == panel.size.x / 2, "middle offer is centered")
	online.free()

func _check_draft_selection() -> void:
	var state := MatchState.new()
	state.start(["甲","乙","丙","丁"])
	var board := Board.new()
	board.room = {"rev":1, "code":"TEST", "game":JSON.parse_string(JSON.stringify(state.view(0)))}
	root.add_child(board)
	var panel := board.draft_panel
	var choices := panel.get_children().filter(func(node): return node is Board.CardPanel.Choice)
	check(choices.size() == 3, "three card faces")
	var commands := []
	board.play.connect(func(action): commands.append(action))
	choices[1].pressed.emit()
	choices[0].pressed.emit()
	state.move(1, {"op":"pick","value":state.offers[1][0]})
	var next_room := board.room.duplicate(true)
	next_room.rev = 2
	next_room.game = JSON.parse_string(JSON.stringify(state.view(0)))
	board.update_room(next_room)
	board.update_room(next_room)
	check(board.draft_panel == panel and panel.selecting and panel.ready_count == 1, "other seats keep current confirmation animation")
	await panel.chosen
	check(commands.size() == 1 and commands[0].value == int(state.offers[0][1]), "send the selected JSON offer once")
	board.retry_unconfirmed_pick()
	check(not board.draft_panel.selecting, "failed pick can be retried")
	state.move(0, commands[0])
	next_room = next_room.duplicate(true)
	next_room.rev = 3
	next_room.game = JSON.parse_string(JSON.stringify(state.view(0)))
	board.update_room(next_room)
	check(board.draft_panel.offers.is_empty(), "confirmed seat waits for other players")
	board.free()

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
	var peer := Board.new()
	peer.room = board.room.duplicate(true)
	peer.room.game = JSON.parse_string(JSON.stringify(state.view(0)))
	root.add_child(peer)
	for seat in [0,2]:
		var ui := board if seat == 2 else peer
		var next := ui.room.duplicate(true)
		next.rev += 1
		state.events[seat].back().rev = next.rev
		next.game = JSON.parse_string(JSON.stringify(state.view(seat)))
		ui.update_room(next)
		if seat == 2:
			check(ui.motion.bench_flips == {0:Vector2i(3,event.after[0])},"JSON rotation uses the owner's physical slot")
			ui._process(0.4)
			ui.update_room(next)
			check(is_equal_approx(ui.motion.elapsed,0.4),"poll does not restart the flip")
			g.set_bench(0,-1,2)
			var removed := next.duplicate(true)
			removed.rev += 1
			removed.game = JSON.parse_string(JSON.stringify(state.view(2)))
			ui.update_room(removed)
			check(ui.motion.bench_flips.is_empty(),"withdrawal during the flip clears the visual")
		else:
			check(ui.motion.kind() == Board.Motion.Kind.AUGMENT and ui.motion.bench_flips.is_empty()
				and ui.motion.queue[0].before.is_empty() and ui.motion.queue[0].after.is_empty()
				and Cards.CARDS[Cards.Id.PANDORA].title in ui.motion.queue[0].caption,"peer sees only the public ability notice")
	peer.free()
	board.free()

func _check_five_hands() -> void:
	var state := MatchState.new()
	state.start(["A","B","C","D"])
	var picks := [Cards.Id.PANDORA,Cards.Id.HEROIC,Cards.Id.FORGE]
	for number in range(1,6):
		if number <= 3:
			check(state.stage == "draft","draft before each of the first three hands")
			for seat in range(4):
				var options: Array = state.view(seat).offers
				check(options.size() == 3,"three draft choices")
				for card in options:
					check(not state.game.has_card(seat,card),"candidate is new to this seat")
				state.offers[seat] = [picks[number-1]]
				check(state.move(seat,{"op":"pick","value":picks[number-1]}),"pick for each seat")
			state = _restored(state)
		check(state.stage == "play" and state.game.number == number,"hands four and five deal immediately")
		var pool: Array = state.view(0).cards
		check(pool == picks.slice(0,mini(number,3)), "pool stays in acquisition order across hands")
		var active := state.game.turn
		var power: Dictionary = state.game.powers[active]
		check(power.bench == [-1,-1],"per-hand bench resets")
		if number >= 2:
			check(state.game.double_draws.size() == 2,"second augment also affects opening draw")
			check(state.move(active,{"op":"bench","value":0,"extra":state.game.hands[active][0]}),"first augment still accepts bench actions")
		if number >= 3:
			var source: int = state.game.hands[active].find_custom(func(face): return face != state.game.wildcard)
			check(state.move(active,{"op":"item","card":Cards.Id.FORGE,"value":source}),"third augment grants its item")
			state = _restored(state)
			check(state.game.item_wait(active,Cards.Id.FORGE)==8 and state.game.powers[active].bench[0]>=0,"reconnect retains the pool and its hand state")
		state.game.phase = Round.Phase.FINISHED
		state.advance()
		if number < 5:
			check(state.stage == "between","wait for all players before next hand")
			for seat in range(4):
				check(state.move(seat,{"op":"next"}),"accept next hand")
	check(state.stage == "finished" and state.history.size() == 5,"only the fifth settlement finishes the match")

func _restored(state: RefCounted) -> MatchState:
	var replay := MatchState.new()
	replay.restore(state.save())
	return replay

func _check_stacking() -> void:
	var state := MatchState.new()
	var g := state.game
	g.augment_pools[0] = [Cards.Id.GRAB_BAG,Cards.Id.REFORGE,Cards.Id.LAST_DANCE]
	g.start_hand()
	check(g.phase == Round.Phase.EXCHANGE and not g.needs_exchange_draw(),"grab bag stays distinct from last dance")
	state = _restored(state)
	g = state.game
	check(g.finish_exchange() and g.phase == Round.Phase.REFORGE,"second opening effect follows first after restore")
	check(g.reforge([]) and g.phase == Round.Phase.DISCARD,"dealer draws after all opening effects")
	g.augment_pools[0] = [Cards.Id.FORGE,Cards.Id.COPY,Cards.Id.HEROIC]
	g.hands[0] = [0,1,2,3]
	g.wildcard = 33
	g.drawn = 3
	g.double_draws = [2,3]
	check(g.use_item(2,-1,Cards.Id.FORGE) and g.double_draws==[33,3],"item updates a heroic draw")
	check(g.use_item(0,1,Cards.Id.COPY),"second item has its own charge")
	check(g.discard_pair([1,3]) and g.item_wait(0,Cards.Id.FORGE)==6 and g.item_wait(0,Cards.Id.COPY)==4,"both cooldowns count physical discards")
	g.augment_pools[0] = [Cards.Id.HEROIC,Cards.Id.ORACLE]
	g.hands[0] = WAITING + [2,3]
	g.double_draws = [2,3]
	g.drawn = 3
	g.phase = Round.Phase.DISCARD
	var suggested := g.recommended_discards(0)
	check(suggested.size()==2 and g.discard_pair(suggested),"oracle recommends a legal heroic pair")
	g.augment_pools[0] = [Cards.Id.ASCENSION,Cards.Id.SOLO,Cards.Id.CHARACTERS]
	g.hands[0] = WAITING + [0]
	g.double_draws.clear()
	g.drawn = 31
	g.wall = [0]
	g.powers[0].bonus = 20
	var score := g._score(0)
	check(not score.is_empty() and score.details.get("独自升级")==20 and score.details.get("这是“万”！")==3 and score.details.get("飞升 ×2")*2==score.fan,"sum suit and earned fan before doubling")

func _mouse(at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position=at
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=down
	root.push_input(e,true)

func _drag(source: Vector2, target: Vector2) -> void:
	_mouse(source,true)
	var previous := source
	for at: Vector2 in [source + (target-source).normalized()*24, target]:
		var move := InputEventMouseMotion.new()
		move.position = at
		move.relative = at - previous
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(move,true)
		previous = at
		await process_frame
	_mouse(target,false)
	await process_frame

func _check_bench_conversion() -> void:
	var state := MatchState.new()
	state.stage = "play"
	var g := state.game
	g.turn = 1
	g.phase = Round.Phase.DISCARD
	g.wildcard = 33
	g.wall = [8,12,19]
	g.augment_pools[2] = [Cards.Id.WORTH_WAITING,Cards.Id.PANDORA]
	g.hands[1] = [4]
	g.hands[2] = [3,3,3,4,4,9]
	check(g.set_bench(0,3,2) and g.set_bench(1,3,2),"stage two equal tiles while waiting for another player")
	g.discard(4)
	g.resolve({2:{"kind":"pung"}})
	state = _restored(state)
	g = state.game
	check(g.phase == Round.Phase.CONVERT and g.turn == 2,"reconnect to first pung with conversion pending")
	check(not state.move(1,{"op":"convert","value":3,"extra":1}) and not state.move(2,{"op":"convert","value":9,"extra":1}),"reject another player and mismatched bench face")

	var board := Board.new()
	board.room = {"rev":1,"code":"TEST","members":[{"name":"A"},{"name":"B"},{"name":"C"},{"name":"D"}],
		"game":JSON.parse_string(JSON.stringify(state.view(2)))}
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.set_process(false)
	var moves := []
	board.play.connect(func(cmd): moves.append(cmd))
	await process_frame
	var slot := Vector2(136,800)
	_mouse(slot,true)
	_mouse(slot,false)
	var direct := _restored(state)
	check(moves.size() == 1 and moves.back().op == "convert" and direct.move(2,moves.back())
		and direct.game.powers[2].bench == [3,33] and direct.game.hands[2] == [3,3,9,33],"click second equal slot to convert in place")
	check(not direct.move(2,{"op":"convert","value":3,"extra":0}),"first pung grants exactly one conversion")
	moves.clear()
	var hand: Control = board.controls.get_children().filter(func(c): return c.has_meta("hand_tile"))[0]
	var target := hand.get_global_rect().get_center()
	_mouse(target,true)
	_mouse(target,false)
	var loose := _restored(state)
	check(moves.size() == 1 and moves.back().op == "convert" and loose.move(2,moves.back())
		and loose.game.powers[2].bench == [3,3] and loose.game.hands[2] == [3,3,9,33],"click loose copy without changing either equal bench tile")
	moves.clear()
	await _drag(slot,target)
	check(moves.size() == 1 and moves.back().op == "bench" and state.move(2,moves.back())
		and g.phase == Round.Phase.CONVERT and g.powers[2].bench == [3,-1] and g.hands[2] == [3,3,3,9],"dragging returns only the selected slot and preserves the pending conversion")

	# A reroll may already be authoritative while the table is replaying an earlier face.
	board.motion.show_augment(Cards.Id.PANDORA,"",[],[])
	g.powers[2].bench[0] = 7
	g.hands[2] = [3,3,7,9]
	var updated := board.room.duplicate(true)
	updated.rev += 1
	updated.game = JSON.parse_string(JSON.stringify(state.view(2)))
	board.update_room(updated)
	moves.clear()
	await _drag(Vector2(70,800), Vector2(1350,805))
	check(moves.size() == 1 and moves.back().op == "bench" and state.move(2,moves.back()) and g.powers[2].bench == [-1,-1],"return current rerolled tile during playback")
	check(state.move(2,{"op":"convert","value":7}) and g.hands[2] == [3,3,9,33],"returned tile can be converted from hand")
	board.free()

func _check_bench_return_during_effects() -> void:
	for phase in [Round.Phase.EXCHANGE, Round.Phase.STARGAZE, Round.Phase.REFORGE]:
		var state := MatchState.new()
		state.stage = "play"
		var g := state.game
		g.turn = 1 if phase == Round.Phase.STARGAZE else 2
		g.wildcard = 33
		g.wall = [12,13,14]
		g.hands[2] = [3,5,9]
		g.augment_pools[2] = [Cards.Id.PANDORA,Cards.Id.GRAB_BAG]
		g.powers[2].exchange_pool = [6,7]
		g.effect_seat = 2
		g.effect_card = Cards.Id.GRAB_BAG
		g.phase = Round.Phase.DISCARD
		g.set_bench(0,3,2)
		g.phase = phase
		var board := Board.new()
		board.room = {"rev":1,"code":"TEST","members":[{"name":"A"},{"name":"B"},{"name":"C"},{"name":"D"}],
			"game":JSON.parse_string(JSON.stringify(state.view(2)))}
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var moves := []
		board.play.connect(func(cmd): moves.append(cmd))
		await process_frame
		var hand: Control = board.controls.get_children().filter(func(c): return c.has_meta("hand_tile"))[0]
		await _drag(Vector2(70,800),hand.get_global_rect().get_center())
		check(moves.size() == 1 and moves.back().op == "bench" and state.move(2,moves.back())
			and g.powers[2].bench == [-1,-1] and g.hands[2] == [3,5,9] and g.phase == phase,"return onto hand without spending the pending action in phase %s" % phase)
		check(not state.move(2,{"op":"bench","value":0,"extra":5}),"deposit stays restricted during other effects")
		board.free()

func _check_dance_and_settlement() -> void:
	var state := MatchState.new()
	state.stage = "play"
	var g := state.game
	var seat := 2
	g.turn = seat
	g.effect_seat = seat
	g.effect_card = Cards.Id.LAST_DANCE
	g.phase = Round.Phase.EXCHANGE
	g.number = 3
	g.wildcard = 33
	g.augment_pools[seat] = [Cards.Id.LAST_DANCE, Cards.Id.CHEF]
	g.hands[seat] = [1,2,5,5,7,9,11,18,21,25,27,28,33]
	g.powers[seat].exchange_pool = [3,8,10]
	var board := Board.new()
	board.room = {"rev":1,"code":"TEST","members":[{"name":"A"},{"name":"B"},{"name":"C"},{"name":"D"}],
		"game":JSON.parse_string(JSON.stringify(state.view(seat)))}
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var moves := []
	board.play.connect(func(command): moves.append(command))
	check(board.item_bar.toggle.disabled and board.item_bar.card == Cards.Id.CHEF,"item bar stays visible during exchange")
	for step in range(3):
		await process_frame
		var buttons := board.controls.get_children().filter(func(node): return node is Board.HandTile)
		var pool_tile: Button = buttons[board.g.hand.size()]
		var hand_tile: Button = buttons[0]
		var from := pool_tile.get_global_rect().get_center()
		var to := hand_tile.get_global_rect().get_center()
		if step == 0:
			to = Vector2(1350,805)
		if step == 2:
			await _drag(to,from)
		else:
			await _drag(from,to)
		check(moves.size() == step+1,"each dance drag sends exactly one move")
		if moves.size() != step+1:
			board.free()
			return
		var expected: int = -1 if step == 0 else board._hand_order(board.g)[0]
		check(moves.back().op == "swap" and moves.back().value == 0 and moves.back().extra == expected,"use server tile indices in both directions")
		check(state.move(seat,moves.back()),"server accepts the dragged exchange")
		var update := board.room.duplicate(true)
		update.rev += 1
		update.game = JSON.parse_string(JSON.stringify(state.view(seat)))
		board.update_room(update)
	g.phase = Round.Phase.FINISHED
	state.advance()
	var result := board.room.duplicate(true)
	result.rev += 1
	result.game = JSON.parse_string(JSON.stringify(state.view(seat)))
	board.update_room(result)
	board._process(60)
	board.update_room(result)
	check(is_instance_valid(board.settlement) and board.controls.get_child_count() == 0,"finished breakdown stays above scores through polling")
	var next: Button = board.settlement.find_children("*","Button",true,false)[0]
	check(next.text == "下一步","advance button appears after breakdown")
	next.pressed.emit()
	check(board.settlement == null and board.controls.get_child_count() > 0,"next opens per-hand scores")
	board.free()

func _check_listen_and_hover() -> void:
	var state := MatchState.new()
	state.stage = "play"
	var g := state.game
	g.phase = Round.Phase.DISCARD
	g.turn = 2
	g.drawn = 28
	g.wildcard = 33
	g.hands[2] = WAITING + [28]
	g.rivers[1] = [28]
	g.wall = [29,0]
	var board := Board.new()
	board.room = {"rev":1,"code":"TEST","members":[{"name":"A"},{"name":"B"},{"name":"C"},{"name":"D"}],
		"game":JSON.parse_string(JSON.stringify(state.view(2)))}
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tiles := board.controls.get_children().filter(func(node): return node is Board.HandTile)
	var mouse := InputEventMouseMotion.new()
	mouse.position = tiles.back().get_global_rect().get_center()
	root.push_input(mouse,true)
	check(board.motion.hovered_face == 28,"network board tracks hovered printed face")
	board.refresh()
	check(board.motion.hovered_face == 28,"refresh preserves stationary hover")
	mouse.position = Vector2(60,610)
	root.push_input(mouse,true)
	check(board.motion.hovered_face == -1,"leaving the hand clears network highlight")
	var actions := []
	board.play.connect(func(action): actions.append(action))
	var buttons := board.controls.find_children("*","Button",true,false)
	for button in buttons:
		if button.text == "听牌": button.pressed.emit()
	var picker = board.controls.get_child(-1)
	var target: Button = picker.buttons.back()
	mouse.position = target.get_global_rect().get_center()
	root.push_input(mouse,true)
	check(target.listen_candidate and picker.preview.has(3) and picker.preview.has(0),"JSON hand candidates and winning faces")
	check(picker.remaining[28] == 2,"own discard and a visible river copy are both counted")
	target.pressed.emit()
	check(actions.size()==1 and state.move(2,actions[0]),"JSON ready declaration from nonzero seat")
	board.free()
	state = _restored(state)
	check(state.game.listening(2) and state.view(0).listen_discards.is_empty(),"restore ready mode and keep discard choices private")
	state.game._draw(2)
	check(state.view(2).win and not state.move(2,{"op":"discard","value":31}),"winning draw awaits explicit decision")
	check(state.move(2,{"op":"skip_win"}) and state.game.rivers[2].back()==0,"skip self-win from restored seat")
	state.game.phase = Round.Phase.CLAIM
	state.game.turn = 1
	state.game.offered = 0
	check(state.view(2).claims == [{"kind":"win"}] and state.move(2,{"op":"claim","value":-1}),"ready player can explicitly skip a discard win")

func _check_pool_ui() -> void:
	var state := MatchState.new()
	state.stage = "play"
	state.game.augment_pools[0] = [Cards.Id.PANDORA,Cards.Id.FORGE,Cards.Id.COPY]
	state.game.augment_pools[2] = [Cards.Id.SWAP_DOTS]
	state.game.augment = Cards.Id.PANDORA
	state.game.start_hand()
	var board := Board.new()
	board.room = {"rev":1,"code":"TEST","members":[{"name":"A"},{"name":"B"},{"name":"C"},{"name":"D"}],
		"game":JSON.parse_string(JSON.stringify(state.view(0)))}
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for owner in range(4):
		var badge := board.badges[owner]
		var move := InputEventMouseMotion.new()
		move.position = badge.get_global_rect().get_center()
		root.push_input(move,true)
		check(root.gui_get_hovered_control() == badge,"seat badge receives hover")
		if owner == 0 or owner == 2:
			await create_timer(1.0).timeout
			var windows := root.get_embedded_subwindows()
			check(windows.size() == 1,"hover opens a tooltip window")
			if windows.size() == 1:
				var lists := windows[0].find_children("*","VBoxContainer",true,false)
				check(not lists.is_empty(),"tooltip contains the card list")
				if not lists.is_empty():
					var list: VBoxContainer = lists[0]
					check(is_equal_approx(list.size.y,list.get_child(2).get_rect().end.y),"tooltip ends at the third slot after wrapping")
		var slots: VBoxContainer = badge._make_custom_tooltip(badge.tooltip_text)
		check(slots.get_child_count() == 3,"each seat has three vertical slots")
		var owned := state.game.cards_for(owner)
		for i in range(3):
			var slot := slots.get_child(i)
			if i >= owned.size():
				check(slot.get_child_count() == 0,"unselected slot stays empty")
			else:
				var labels := slot.find_children("*","Label",true,false)
				var icons := slot.find_children("*","TextureRect",true,false)
				check(labels[0].text == Cards.CARDS[owned[i]].title and labels[1].text == Cards.rule(owned[i]) and icons[0].texture == Board.CardPanel.Choice.Illustrations.icon(owned[i]),"JSON seat selections keep their order, icons and rules")
		slots.free()
	check(board._bench_enabled() and board.item_bar.card == Cards.Id.FORGE,"bench and item controls coexist in JSON view")
	var selector: OptionButton = board.controls.find_children("*","OptionButton",true,false)[0]
	selector.item_selected.emit(1)
	var sent := []
	board.play.connect(func(action): sent.append(action))
	board.item_bar.used.emit(0,1)
	check(board.item_bar.card == Cards.Id.COPY and sent[0].card == Cards.Id.COPY,"second item sends its own card id")
	state.game.turn = 1
	state.events[0].clear()
	var update := board.room.duplicate(true)
	update.rev += 1
	update.game = JSON.parse_string(JSON.stringify(state.view(0)))
	board.update_room(update)
	check(is_instance_valid(board.item_bar) and board.item_bar.toggle.disabled,"show owned items on another seat's turn")
	board.room.game.erase("seat_cards")
	board.refresh()
	for owner in range(1,4):
		check(board.badges[owner].visible and not board.badges[owner].cards_available,"missing legacy picks keep opponent badges visible")
	board.g.erase("progress")
	board.g.cards = [float(Cards.Id.SOLO),float(Cards.Id.LAST_DANCE)]
	board.g.bonus = 30.0
	board.g.active_draws = 4.0
	board._update_badges()
	check(board.badges[0].progress.get(Cards.Id.SOLO)=="累计 +30 番" and board.badges[0].progress.get(Cards.Id.LAST_DANCE,"").contains("4 / 8"),"legacy JSON keeps bonus and draw progress")
	check(board.badges[1].progress.is_empty(),"legacy bonus remains private")
	board.free()

func _run() -> void:
	_check_online_draft_layout()
	await _check_draft_selection()
	_check_motion()
	_check_bench_controls()
	await _check_bench_conversion()
	await _check_bench_return_during_effects()
	_check_listen_and_hover()
	_check_five_hands()
	_check_stacking()
	await _check_pool_ui()
	await _check_dance_and_settlement()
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
