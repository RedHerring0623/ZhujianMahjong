extends Node

# Each take uses the script's file number, a safe start inside the leading
# silence (seconds), and gain in dB. Keep the original recordings untouched.
# The QL takes are matched to about -21 LUFS, with headroom for tile sounds.
const WEAVER := 1
const BANKS := {
	WEAVER: {"prefix":"QL", "lines":{
		"preview":[["01",0.16,2.4]],
		"confirm":[["02",0.23,2.5]],
		"opening":[["03",0.28,3.0]],
		"dealer":[["04",0.26,3.5]],
		"pick":[["05",0.25,0.9]],
		"chow":[["06",0.08,1.4],["07",0.25,0.6]],
		"pung":[["08",0.26,1.6],["09",0.17,0.0]],
		"kong":[["10",0.22,3.4]],
		"concealed":[["11",0.0,3.0]],
		"added":[["12",0.0,4.6]],
		"listen":[["13",0.26,-0.3],["14",0.05,2.1]],
		"thread":[["15",0.0,1.1]],
		"weave":[["16",0.25,1.8],["17",0.27,2.6],["18",0.25,1.7]],
		"woven_win":[["19",0.26,1.1]],
		"self_draw":[["20",0.21,-0.6],["21",0.24,0.3]],
		"win":[["22",0.03,0.1],["23",0.12,-0.8]],
		"rob_kong":[["24",0.10,3.4]],
		"kong_win":[["25",0.23,1.3]],
		"discard_loss":[["26",0.22,2.2]],
		"draw":[["27",0.10,-2.4]],
		"first":[["28",0.28,0.5]],
		"tied":[["29",0.03,0.2]],
		"other":[["30",0.26,2.5]]
	}}
}

var player: AudioStreamPlayer
var _next_take := {}
var _waiting := []
var _active := ""

static func path_for(prefix: String, take: String) -> String:
	return "res://assets/audio/characters/%s/%s%s.mp3" % [prefix,prefix,take]

func stop() -> void:
	_active = ""
	_waiting.clear()
	if player:
		player.stop()

func preview(id: int) -> void:
	stop()
	say(id,"preview",true)

# A single voice channel persists across panel rebuilds. A new action can
# replace stale chatter, while ordered lines (winner, then payer) never overlap.
func say(id: int, cue: String, follow := false) -> void:
	if not BANKS.has(id) or not BANKS[id].lines.has(cue):
		return
	if not follow:
		stop()
	_waiting.append([id,cue])
	if not player or not player.playing:
		_next()

func _next() -> void:
	_active = ""
	while not _waiting.is_empty():
		var request: Array = _waiting.pop_front()
		var bank: Dictionary = BANKS[request[0]]
		var takes: Array = bank.lines[request[1]]
		var key: String = bank.prefix+request[1]
		var index: int = _next_take.get(key,0)
		var take: Array = takes[index]
		var path := path_for(bank.prefix,take[0])
		if not ResourceLoader.exists(path):
			continue
		var stream := load(path) as AudioStream
		if not stream:
			continue
		if not player:
			player = AudioStreamPlayer.new()
			player.finished.connect(_next)
			add_child(player)
		_next_take[key] = (index+1)%takes.size()
		_active = request[1]
		player.stream = stream
		player.volume_db = take[2]
		player.play(take[1])
		return
