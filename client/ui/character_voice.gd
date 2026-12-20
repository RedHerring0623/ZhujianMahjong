extends Node

const WEAVER := 1
const DRUMMER := 2
const UMBRELLA := 3
const STORYTELLER := 4
const CHIME := 5

enum Priority { TILE, COMMENT, SKILL, CALL, SETTLEMENT, WIN }

static func priority(cue: String) -> int:
	if cue.begins_with("P"): return Priority.TILE
	match cue:
		"self_draw","win","rob_kong","kong_win","woven_win","reveal_self","reveal_win","reveal_rob":
			return Priority.WIN
		"draw","discard_loss","first","tied","other":
			return Priority.SETTLEMENT
		"listen","riddle","chow","finish_chow","pung","kong","concealed","added":
			return Priority.CALL
		"weave","lead","hang","open","shelter","tie","echo","miss":
			return Priority.SKILL
	return Priority.COMMENT

# The scripts share 01-14 and 20-30. Repeated cues cycle through their takes.
const ACTIONS := ["preview","confirm","opening","dealer","pick","chow","chow","pung","pung",
	"kong","concealed","added","listen","listen"]
const RESULTS := ["self_draw","self_draw","win","win","rob_kong","kong_win",
	"discard_loss","draw","first","tied","other"]

# [safe start in seconds, gain in dB], five consecutive recordings per row.
# Keep the natural pauses and leave headroom for simultaneous tile sounds.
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
	CHIME: _bank("AM",["tie","tie","echo","echo","miss"],[
		[0.05,-5.9],[0.16,-6.9],[0.12,-6.8],[0.03,-6.3],[0.03,-6.6],
		[0.01,-7.9],[0.00,-5.0],[0.25,-7.7],[0.26,-7.4],[0.17,-6.8],
		[0.17,-6.9],[0.17,-6.7],[0.20,-6.8],[0.03,-6.4],[0.03,-6.4],
		[0.21,-6.5],[0.00,-4.7],[0.25,-6.2],[0.16,-6.4],[0.18,-6.5],
		[0.18,-7.6],[0.18,-8.1],[0.05,-6.0],[0.17,-6.7],[0.18,-6.2],
		[0.03,-6.7],[0.06,-5.7],[0.20,-6.4],[0.12,-6.9],[0.03,-5.3],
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
	var by_take := {}
	for cue in lines:
		for take in lines[cue]:
			by_take[take[0]] = take
	return {"prefix":prefix,"lines":lines,"by_take":by_take}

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

# The mixer can finish one frame before the finished signal reaches the
# main thread. A late signal must never clear a newly started recording.
func _sync_player() -> void:
	if player and not player.playing and not _active.is_empty():
		_next()

func announce_tiles(id: int, first: int, second := -1) -> void:
	_sync_player()
	# Never interrupt speech or build a backlog of old discards. Two faces
	# from the same throw stay in their original order, even if identical.
	if not _waiting.is_empty() or not _active.is_empty():
		return
	for face in [first,second]:
		if face >= 0 and face < 34:
			say(id,"P%02d"%(face+1),true)

# Only explicit sequences (a double throw, winner then payer, etc.) use
# follow. Competing actions share one channel and at most one peer can wait.
func say(id: int, cue: String, follow := false, intro: AudioStream = null) -> void:
	if not BANKS.has(id) or not BANKS[id].lines.has(cue):
		return
	_sync_player()
	if not follow and not _active.is_empty():
		var level := priority(cue)
		var current := priority(_active)
		if level<current and not (level==Priority.SKILL and current==Priority.CALL): return
		if level>current:
			stop()
		elif level<Priority.SKILL or not _waiting.is_empty():
			return
	var bank: Dictionary = BANKS[id]
	var takes: Array = bank.lines[cue]
	var key: String = bank.prefix+cue
	var index: int = _next_take.get(key,0)
	# Reserve the next variation only when the current one starts playing.
	if intro:
		_waiting.append({"cue":cue,"stream":intro,"start":0.0,"gain":0.0})
	_enqueue(bank,takes[index],cue,key,(index+1)%takes.size())

# Audition exactly the tapped take, without advancing the in-game variation.
func audition(id: int, code: String) -> void:
	stop()
	if BANKS.has(id) and BANKS[id].by_take.has(code):
		_enqueue(BANKS[id],BANKS[id].by_take[code],"preview")

func _enqueue(bank: Dictionary, take: Array, cue: String, key := "", next := 0) -> void:
	var path := path_for(bank.prefix,take[0])
	if ResourceLoader.exists(path):
		var stream := load(path) as AudioStream
		if stream:
			_waiting.append({"cue":cue,"stream":stream,"start":take[1],"gain":take[2],"key":key,"next":next})
	if _active.is_empty():
		_next()

func _next() -> void:
	_active = ""
	if _waiting.is_empty(): return
	if not player:
		player = AudioStreamPlayer.new()
		player.finished.connect(_sync_player)
		add_child(player)
	var request: Dictionary = _waiting.pop_front()
	if not request.get("key","").is_empty():
		_next_take[request.key] = request.next
	_active = request.cue
	player.stream = request.stream
	player.volume_db = request.gain
	player.play(request.start)

func remaining_seconds() -> float:
	if not player or not player.playing: return 0.0
	var seconds := maxf(0.0,player.stream.get_length()-player.get_playback_position())
	for request in _waiting:
		seconds += request.stream.get_length()-request.start
	return seconds
