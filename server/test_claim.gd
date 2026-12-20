extends SceneTree
# Deterministic, legal claim window for reconnection and UI tests.
const Referee = preload("match.gd")

func _initialize() -> void:
	var match_state := Referee.new()
	match_state.start(["茶客0","茶客1","人机 3","人机 4"])
	var game := match_state.game
	game.rng.seed = 385
	match_state._start_hand()
	game.turn = 0
	game.dealer = 0
	game.phase = Referee.Round.Phase.DISCARD
	game.wildcard = 32
	game.drawn = 4
	game.hands = [[0,0,1,2,6,12,13,15,19,23,25,28,31,4],
		[2,3,4,4,8,11,12,13,18,19,28,30,33],
		[0,0,7,9,10,12,13,14,21,24,27,27,29],
		[1,1,5,6,8,9,10,16,20,21,22,30,31]]
	game.wall = [20,21,22,23,16,2,3,27,26,28,33,7]
	var before := OS.get_cmdline_user_args().has("--before")
	var payload := Referee.new().process_command({"state":match_state.save(),"seat":0,
		"action":{"op":"discard","value":4},"bots":[2,3],"resume_bots":before})
	if payload.has("error") or (not before and payload.views[1].claims.is_empty()):
		printerr("FAIL no claim")
		quit(1)
		return
	var file := FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
	file.store_string(JSON.stringify(payload))
	file.close()
	quit()
