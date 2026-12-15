extends SceneTree

const MatchState = preload("match.gd")
var peer := StreamPeerTCP.new()

func _initialize() -> void:
	MatchState.Cards.load_mods()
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
		peer.put_utf8_string(JSON.stringify(MatchState.new().process_command(cmd)))
	quit()
