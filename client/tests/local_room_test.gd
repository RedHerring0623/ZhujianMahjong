extends SceneTree

const Room = preload("res://local_room.tscn")
const Store = preload("res://game/local_store.gd")
const Hex = preload("res://game/local_hex.gd")
const Driver = preload("res://tests/local_hex_test.gd")
const Choice = preload("res://ui/augment_choice.gd")
const HandTile = preload("res://ui/hand_tile.gd")
const Cards = preload("res://game/augments.gd")
const Motion = preload("res://ui/table_playback.gd")
const Phone = preload("res://ui/phone.gd")
var failures := 0
var page
var store := Store.new(":memory:")

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ",message)
		failures += 1

func _press(text: String) -> void:
	for b in page.find_children("*","Button",true,false):
		if b.text == text and b.is_visible_in_tree() and not b.disabled:
			b.pressed.emit()
			return
	check(false,"missing button " + text)

func _join() -> void:
	var deadline := Time.get_ticks_msec()+15000
	while page.worker != null and Time.get_ticks_msec() < deadline:
		await process_frame
	check(page.worker == null,"local worker completed")
	check(not page.has_node("PhoneDialog"),"action accepted: "+page.session.error)

func _run() -> void:
	page = Room.instantiate()
	store.set_bot_level(1)
	page.store = store
	root.add_child(page)
	check(page.find_children("*","HTTPRequest",true,false).is_empty(),"no login, polling or network client")
	check(not page.panel.has_node("BotDifficulty") and not page.panel.has_node("CharacterSwitch"),"only settings edits preferences")
	check(page.find_children("*","Label",true,false).filter(func(l): return l.text.ends_with("·困难")).size()==3,"three difficult names")
	_press("开始五局对战")
	await _join()
	check(page.board.g.ready == 3 and page.board.g.offers.size() == 3,"fresh three-bot draft")
	check(page.board.room.game.bot_levels==[1,1,1,1],"new room inherits difficult bots")
	_press("菜单" if Phone.active else "牌桌菜单")
	_press("提前结束对局")
	_press("取消")
	check(page.board != null and not store.progress().is_empty(),"cancel preserves the active match")
	_press("菜单" if Phone.active else "牌桌菜单")
	_press("提前结束对局")
	_press("结束对局")
	await _join()
	check(page.board == null and store.profile().matches == 0,"leave the draft without a charge")
	await _match()
	page.free()
	await create_timer(0.25).timeout
	print("Offline room UI: %d failures." % failures)
	quit(1 if failures else 0)

func _match() -> void:
	var state := Hex.LocalState.new()
	state.game.multiplayer_names = Hex.NAMES
	state.game.rng.seed = 219
	state.draft()
	for seat in range(4):
		state.offers[seat] = [Cards.Id.ONES,Cards.Id.QUICK_START,Cards.Id.PANDORA]
	state.run_bots(Hex.BOTS)
	store.save_hex("board",0,state.save())
	page._reload()
	check(not page.find_child("BotDifficulty",true,false),"a resumed game does not offer a level switch")
	check(page.find_children("*","Label",true,false).filter(func(label): return label.text.ends_with("·一般")).size()==3,
		"the saved level takes precedence over the current preference")
	_press("继续第 1 局")
	await _join()
	var picks := 0
	var settlements := 0
	var returned := false
	var discarded := false
	var pickup := false
	for step in range(600):
		if failures:
			return
		var board = page.board
		var g: Dictionary = board.room.game
		for event in g.events:
			if discarded and event.kind == "draw" and event.owner == 0:
				pickup = true
		while not board.motion.actions_ready():
			board._process(5.0)
		check(board.g == g,"playback arrives at the live decision")
		if g.stage == "draft":
			var panel = board.draft_panel
			var choices := panel.get_children().filter(func(c): return c is Choice) as Array
			check(choices.size() == 3 and panel.local_draft,"three local draft cards")
			choices[0].pressed.emit()
			await panel.chosen
			picks += 1
		elif g.stage in ["between","finished"]:
			settlements += 1
			if not board.settlement.finished():
				_press("跳过动画")
			_press("下一步")
			if g.stage == "finished":
				check(store.profile().points == g.scores[0] and store.profile().matches == 1,"final account already updated")
				_press("返回房间")
				check(page.board == null and page.session.room.status == "waiting","return to the same room")
				break
			check(store.profile().matches == 0,"no early posting from the results page")
			_press("继续下一局" if g.carry.is_empty() else "跳过留牌")
		elif not discarded:
			check(board._seat_title(1).contains("人机 1·一般") and board._player_title(3)=="人机 3·一般","saved bot names on the board and results")
			board.set_process(false)
			for tile in board.controls.get_children():
				if tile is HandTile and not tile.disabled:
					tile.pressed.emit()
					if Phone.active:
						check(tile.armed and page.worker==null,"first tap only selects the tile")
						tile.pressed.emit()
					discarded = true
					break
			check(discarded and page.worker != null and page.blocker.visible,"first discard locks repeated input")
			board.play.emit({"op":"discard","value":g.hand[0]})
			await _join()
			_check_discard_audio(board)
			board.set_process(true)
			continue
		elif not returned and pickup:
			var rev: int = board.room.rev
			_press("菜单" if Phone.active else "牌桌菜单")
			_press("暂离牌桌")
			check(page.board == null and store.profile().matches == 0,"pause does not settle")
			_press("继续第 1 局")
			await _join()
			check(page.board.g.hand == g.hand and page.board.room.rev == rev,"resume exact hand")
			returned = true
			continue
		else:
			board.play.emit(Driver.action_for(g))
		await _join()
	check(discarded and pickup and returned,"discard through three bots to another draw and resume")
	check(picks == 3 and settlements == 5,"three picks, five settlements")

func _check_discard_audio(board) -> void:
	var motion: Motion = board.motion
	# The headless display normally leaves the table's effects channel unmounted.
	if not motion.landing:
		motion.landing = AudioStreamPlayer.new()
		motion.add_child(motion.landing)
	var player := motion.landing
	check(motion.kind() == Motion.Kind.DISCARD and motion.queue[0].owner == 0,"first accepted discard is ours")
	board.voice.stop()
	board._process(0.05)
	check(player.playing and player.stream == Motion.SLIDE_SOUND,"hear the tile leave our hand")
	var take := "XMP%02d.mp3" % (motion.queue[0].tile+1)
	check(not board.g.has("characters") and board.voice.player.playing and board.voice.player.stream.resource_path.ends_with(take),"announce the exact tile even without skills")
	player.stop()
	board.refresh()
	board._process(0.35)
	check(not player.playing,"refresh does not repeat the slide")
	# One slow frame crosses both the impact and the end of the hold.
	board._process(0.32)
	check(player.playing and player.stream == Motion.LAND_SOUND,"own tile still lands audibly on a slow frame")
	player.stop()
	check(motion.kind() == Motion.Kind.DRAW,"next bot draws after our discard")
	board._process(1.0)
	check(motion.kind() == Motion.Kind.DISCARD and motion.queue[0].owner == 1,"next bot discards")
	board._process(0.1)
	check(not player.playing,"other seats do not play our slide")
	board._process(0.34)
	check(player.playing and player.stream == Motion.LAND_SOUND,"bot keeps its landing sound")
	player.stop()
	board._process(0.15)
	check(not player.playing,"impact plays only once")
