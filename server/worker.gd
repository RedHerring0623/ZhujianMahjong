extends SceneTree

const MatchState = preload("match.gd")
var peer := StreamPeerTCP.new()

func _initialize() -> void:
	call_deferred("_serve")

func _serve() -> void:
	peer.connect_to_host("127.0.0.1", int(OS.get_environment("MAHJONG_WORKER_PORT")))
	while peer.get_status() == StreamPeerTCP.STATUS_CONNECTING:
		peer.poll()
		OS.delay_msec(5)
	if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		quit(1)
		return
	peer.set_no_delay(true)
	peer.put_utf8_string(OS.get_environment("MAHJONG_WORKER_KEY"))
	while true:
		var message := peer.get_utf8_string()
		if message.is_empty():
			break
		var cmd: Dictionary = JSON.parse_string(message)
		var state := MatchState.new()
		var pending := {}
		if cmd.has("names"):
			state.start(cmd.names)
		else:
			state.restore(cmd.state)
			if not state.move(cmd.seat, cmd.action):
				peer.put_utf8_string(JSON.stringify({"error":"该操作不符合当前牌局规则"}))
				continue
		var bots := Array(PackedInt32Array(cmd.get("bots", [])))
		var failed := false
		while true:
			pending = state.advance(bots)
			var game := state.game
			if state.stage == "play" and game.phase == game.Phase.DISCARD and game.listening(game.turn) and not game.can_self_win():
				if not game.discard_pickup():
					failed = true
					break
				continue
			var acted := false
			for seat in bots:
				var action := state.bot_command(seat)
				if not action.is_empty():
					acted = state.move(seat, action)
					failed = not acted
					break
			if not acted:
				break
		if failed:
			peer.put_utf8_string(JSON.stringify({"error":"人机操作失败"}))
			continue
		var views := []
		for seat in range(4):
			views.append(state.view(seat, pending))
		peer.put_utf8_string(JSON.stringify({"state":state.save(),"views":views,"stage":state.stage,"scores":state.game.scores}))
	quit()
