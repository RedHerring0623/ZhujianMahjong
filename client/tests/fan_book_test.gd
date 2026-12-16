extends SceneTree

const Book = preload("res://ui/fan_book.gd")
const Guide = preload("res://game/fan_guide.gd")
const Scoring = preload("res://game/scoring.gd")
const State = preload("res://game/match_state.gd")
const Board = preload("res://ui/online_board.gd")
const Phone = preload("res://ui/phone.gd")
var failures := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		printerr("FAIL: ",what)
		failures += 1

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var book := Book.new()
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
	book._search("十三幺")
	check(book.matches.size()==1 and book.matches[0].value==88,"search")
	book._search("不存在的牌")
	check(book.matches.is_empty(),"no results")
	book._close()

	var state := State.new()
	state.game.start_hand()
	state.stage = "play"
	state.events = [[],[],[],[]]
	var view: Dictionary = JSON.parse_string(JSON.stringify(state.view(0)))
	var board := Board.new()
	board.room = {"rev":1,"code":"42","members":[{"name":"甲"},{"name":"乙"},{"name":"丙"},{"name":"丁"}],"game":view}
	root.add_child(board)
	board.selected = [1]
	board._open_fans()
	board.book._select(2)
	board.update_room(board.room.duplicate(true))
	check(board.book.section==2 and board.cancel_action() and board.selected==[1],"no loss of selection on repeated JSON poll")
	board.free()
	await process_frame
	print("81 scored examples, section, search and JSON overlay tests: %d failures." % failures)
	quit(int(failures>0))
