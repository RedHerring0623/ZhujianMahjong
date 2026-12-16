extends SceneTree

const Book = preload("res://ui/fan_book.gd")
const Guide = preload("res://game/fan_guide.gd")
const Scoring = preload("res://game/scoring.gd")
const State = preload("res://game/match_state.gd")
const Board = preload("res://ui/online_board.gd")
const Store = preload("res://game/local_store.gd")
const Phone = preload("res://ui/phone.gd")
var failures := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		printerr("FAIL: ",what)
		failures += 1

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var store := Store.new(":memory:")
	var win := {"winner":0,"delta":[24,-8,-8,-8],"details":{"清一色":24,"自摸":1,"飞升 ×2":25}}
	var lost := {"winner":1,"delta":[-8,24,-8,-8],"details":{"大三元":88}}
	var earlier := {"winner":0,"delta":[24,-8,-8,-8],"details":{"七对":24,"自摸":1,"无番和":0}}
	check(not store.settle_standard("one",win).is_empty(),"standard receipt")
	check(store.save_hex("hex",0,"saved") and not store.settle_hex("hex",1,[lost,earlier,win]).is_empty(),"local receipts")
	var profile := store.profile()
	var names := store.scored_fans()
	check(store.error.is_empty() and names.size()==4 and not names.has("无番和") and store.profile()==profile,"read-only distinct positive names")
	var book := Book.new()
	book.track(names,[{"winner":0,"details":{"箭刻":2}}])
	check(book.discovered.size()==4 and book.discovered.has("清一色") and not book.discovered.has("大三元"),"own paid fans plus current room")
	root.add_child(book)
	check(book.matches.size()==81 and book.rows.get_child_count()==81,"full fan table")
	var all := {}
	for entry in book.catalog:
		var s: Dictionary = entry.example
		var scored := Scoring.evaluate(s.hand,s.melds,-1,s.hand[s.win],s.flags,0,0,s.flowers)
		check(scored.get("details",{}).has(entry.name),"%s: %s" % [entry.name,scored])
		check(Guide.NOTES.has(entry.name) and not all.has(entry.name),entry.name)
		all[entry.name] = true
	await process_frame
	await process_frame
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../build/fan-book.png"))
		book._select(3)
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../build/fan-book-progress.png"))
	book.search.text = "清一色"
	book.search.text_changed.emit(book.search.text)
	check(book.matches.size()==1 and book.rows.get_child(0).earned,"actual text field matches scored pattern")
	book.rail.get_child(1).pressed.emit()
	check(book.search.text.is_empty() and book.section==0 and book.matches.size()==23,"section after search clears field")
	for mode in [false,true]:
		book._mode(mode)
		var seen := {}
		for i in 6:
			book._select(i)
			check(not book.matches.is_empty(),"filter not empty")
			for row in book.matches:
				check(not seen.has(row.name),"overlap "+row.name)
				seen[row.name] = true
		check(seen.size()==81,"partition by value or group")
	book._select(-1)
	book.missing_button.pressed.emit()
	check(book.matches.size()==77 and book.matches.all(func(r):return not book.discovered.has(r.name)),"can hide scored fans")
	book.missing_button.pressed.emit()
	book._search("8 番")
	check(not book.matches.is_empty() and book.matches.all(func(r):return r.value==8),"exact value search")
	book._search("十三幺")
	check(book.matches.size()==1 and book.matches[0].value==88,"search")
	book._search("不存在的牌")
	check(book.matches.is_empty(),"no results")
	book._close()

	var state := State.new()
	state.game.start_hand()
	state.stage = "play"
	state.events = [[],[],[],[]]
	var view: Dictionary = JSON.parse_string(JSON.stringify(state.view(1)))
	view.history = [win,lost]
	var board := Board.new()
	board.room = {"rev":1,"code":"42","members":[{"name":"甲"},{"name":"乙"},{"name":"丙"},{"name":"丁"}],"game":view}
	root.add_child(board)
	board.selected = [1]
	var key := InputEventKey.new()
	key.keycode = KEY_F1
	key.pressed = true
	root.push_input(key,true)
	check(is_instance_valid(board.book),"open on F1")
	check(board.book.discovered.keys()==["大三元"] and board.book.scope=="本场","online only counts own seat")
	board.book._select(2)
	board.update_room(board.room.duplicate(true))
	check(board.book.section==2 and board.cancel_action() and board.selected==[1],"no loss of selection on repeated JSON poll")
	root.push_input(key,true)
	root.push_input(key,true)
	check(board.book==null and board.selected==[1],"second F1 returns to the same turn")
	board.free()
	await process_frame
	print("81 scored examples, section, search and JSON overlay tests: %d failures." % failures)
	quit(int(failures>0))
