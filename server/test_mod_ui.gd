extends SceneTree

const Board = preload("res://ui/online_board.gd")
const Cards = preload("res://game/augments.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func _run() -> void:
	Cards.load_mods()
	var rooms: Array = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var board := Board.new()
	board.room = rooms[0]
	check(Cards.signature==board.room.modset,"same client and server signature")
	root.add_child(board)
	check(board.draft_panel.offers.size()==3,"render HTTP draft")
	for room in rooms.slice(1):
		board.update_room(room)
		var remaining := board.motion.queue.size()
		board.update_room(room)
		check(board.motion.queue.size()==remaining,"same revision does not restart playback")
		for i in range(remaining+2):
			if board.motion.actions_ready():
				break
			board._process(3)
		check(board.motion.actions_ready(),"batched replay completes")
		if room.game.stage=="play":
			check(board.g.hand==room.game.hand,"real HTTP hand renders after replay")
			check(board.badges[0].cards.has(int(room.game.cards[0])),"large mod ID survives client JSON")
	board.free()
	print("HTTP mod room playback: %d failures." % failures)
	quit(int(failures>0))
