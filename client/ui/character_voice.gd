extends Node

const WEAVER := 1
const DRUMMER := 2
const UMBRELLA := 3
const STORYTELLER := 4

# The scripts share 01-14 and 20-30. Repeated cues cycle through their takes.
const ACTIONS := ["preview","confirm","opening","dealer","pick","chow","chow","pung","pung",
	"kong","concealed","added","listen","listen"]
const RESULTS := ["self_draw","self_draw","win","win","rob_kong","kong_win",
	"discard_loss","draw","first","tied","other"]

# [safe start in seconds, gain in dB], five consecutive recordings per row.
# Main lines use the original MP3s. Leave headroom for simultaneous tile sounds.
static var BANKS := {
	WEAVER: _bank("QL",["thread","weave","weave","weave","woven_win"],[
		[0.16,2.4],[0.23,2.5],[0.28,3.0],[0.26,3.5],[0.25,0.9],
		[0.08,1.4],[0.25,0.6],[0.26,1.6],[0.17,0.0],[0.22,3.4],
		[0.00,3.0],[0.00,4.6],[0.26,-0.3],[0.05,2.1],[0.00,1.1],
		[0.25,1.8],[0.27,2.6],[0.25,1.7],[0.26,1.1],[0.21,-0.6],
		[0.24,0.3],[0.03,0.1],[0.12,-0.8],[0.10,3.4],[0.23,1.3],
		[0.22,2.2],[0.10,-2.4],[0.28,0.5],[0.03,0.2],[0.26,2.5],
	]),
	# Keep the lead-in on XM15-18 so the drum at 0.14 s lands first.
	DRUMMER: _bank("XM",["lead","lead","finish_chow","finish_chow","expire"],[
		[0.10,0.3],[0.10,2.1],[0.11,1.6],[0.08,1.3],[0.07,0.8],
		[0.08,-3.3],[0.10,-0.2],[0.08,-3.0],[0.11,1.9],[0.09,0.5],
		[0.10,1.5],[0.12,1.2],[0.10,-2.1],[0.12,3.3],[0.00,1.5],
		[0.00,1.9],[0.00,0.3],[0.00,1.0],[0.10,1.0],[0.09,0.1],
		[0.09,0.5],[0.09,0.0],[0.12,1.3],[0.08,3.0],[0.13,1.9],
		[0.16,1.1],[0.13,0.1],[0.12,1.3],[0.13,0.4],[0.16,0.9],
	]),
	UMBRELLA: _bank("TY",["hang","hang","open","shelter","shelter"],[
		[0.23,-1.5],[0.23,1.5],[0.22,-0.2],[0.22,1.2],[0.15,1.2],
		[0.22,0.6],[0.17,-1.0],[0.22,0.4],[0.21,3.6],[0.18,1.4],
		[0.14,1.5],[0.18,-0.3],[0.14,1.7],[0.15,2.2],[0.23,0.1],
		[0.26,1.1],[0.18,0.6],[0.22,1.5],[0.23,0.6],[0.22,1.6],
		[0.23,1.0],[0.22,0.5],[0.20,0.6],[0.23,-1.2],[0.22,0.3],
		[0.26,0.2],[0.23,-0.8],[0.17,0.0],[0.23,0.3],[0.23,1.1],
	]),
	STORYTELLER: _bank("YS",["riddle","riddle","reveal_self","reveal_win","reveal_rob"],[
		[0.20,2.3],[0.18,2.3],[0.16,3.2],[0.15,3.3],[0.22,3.2],
		[0.17,1.3],[0.19,2.6],[0.09,2.7],[0.17,3.6],[0.14,2.5],
		[0.19,3.5],[0.15,3.3],[0.15,2.3],[0.19,3.2],[0.23,2.7],
		[0.21,1.3],[0.13,2.9],[0.23,1.1],[0.25,1.9],[0.25,-0.1],
		[0.26,2.0],[0.05,1.1],[0.06,1.9],[0.24,2.0],[0.23,1.6],
		[0.25,2.4],[0.22,2.9],[0.23,1.2],[0.24,0.7],[0.19,1.3],
	]),
}

var player: AudioStreamPlayer
var _next_take := {}
var _waiting := []
var _active := ""

static func _bank(prefix: String, skills: Array, mix: Array) -> Dictionary:
	var cues := ACTIONS + skills + RESULTS
	var lines := {}
	for i in cues.size():
		var cue: String = cues[i]
		if not lines.has(cue):
			lines[cue] = []
		lines[cue].append(["%02d"%(i+1),mix[i][0],mix[i][1]])
	# Discard takes are already trimmed and levelled during splitting.
	for face in 34:
		var take := "P%02d"%(face+1)
		lines[take] = [[take,0.0,0.0]]
	return {"prefix":prefix,"lines":lines}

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

func announcing_tile() -> bool:
	return _active.begins_with("P")

func announce_tiles(id: int, first: int, second := -1) -> void:
	# Never interrupt speech or build a backlog of old discards. Two faces
	# from the same throw stay in their original order, even if identical.
	if not _waiting.is_empty() or (not _active.is_empty() and not announcing_tile()):
		return
	for face in [first,second]:
		if face >= 0 and face < 34:
			say(id,"P%02d"%(face+1),true)

# A single voice channel persists across panel rebuilds. A new action can
# replace stale chatter. Always finish a public throw before the next action.
func say(id: int, cue: String, follow := false) -> void:
	if not BANKS.has(id) or not BANKS[id].lines.has(cue):
		return
	if not follow and not announcing_tile():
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
