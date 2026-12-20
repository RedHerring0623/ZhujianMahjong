extends RefCounted

const Store = preload("res://game/local_store.gd")
const MatchState = preload("res://game/match_state.gd")
const NAMES := [Store.PLAYER,"人机 1","人机 2","人机 3"]
const BOTS := [1,2,3]

class LocalState extends MatchState:
	func _hand_result() -> Dictionary:
		return Store.hand_record(game)

var store: Store
var room := {}
var error := ""
var _saved := {}
var preferred_character := 0

func _init(database: Store) -> void:
	store = database

func _room(points: int, rev: int) -> Dictionary:
	var members := []
	for seat in range(4):
		members.append({"name":NAMES[seat],"seat":seat,"is_bot":seat != 0,"points":points if seat == 0 else 0})
	return {"local":true,"code":"本地","seat":0,"members":members,"status":"waiting","rev":rev}

func _new_options(lobby: Dictionary) -> bool:
	lobby.bot_level = store.bot_level()
	if not store.error.is_empty():
		return _fail(store.error)
	lobby.character = preferred_character if store.enabled(Store.SKILLS) else 0
	if not store.error.is_empty():
		return _fail(store.error)
	return true

func load_room() -> bool:
	error = ""
	room = {}
	var player := store.profile()
	if player.is_empty():
		return _fail(store.error)
	preferred_character = store.preferred_character()
	if not preferred_character:
		return _fail(store.error)
	_saved = store.progress()
	if not store.error.is_empty():
		return _fail(store.error)
	var lobby := _room(player.points,_saved.get("rev",0))
	if not _saved.is_empty():
		var state := _restore()
		if state == null:
			return false
		lobby.resume_hand = state.game.number + int(state.stage in ["characters","draft"])
		lobby.bot_level = state.game.bot_levels[1]
		lobby.character = state.game.characters[0]
		if state.stage=="characters" and not lobby.character:
			lobby.character = preferred_character
		lobby.completed = state.history.size()
		lobby.pending_points = state.game.scores[0]
		lobby.between = state.stage == "between"
	elif not _new_options(lobby):
		return false
	room = lobby
	return true

func _fail(message: String) -> bool:
	error = message
	return false

# Start every decision from the previous durable checkpoint. This keeps the
# board's replay frames immutable and lets a failed write be retried safely.
func _restore() -> LocalState:
	var state := LocalState.new()
	state.viewers = [0]
	if not _saved.is_empty():
		if not state.restore(_saved.state) or state.total_hands != 5 or state.stage not in ["characters","draft","play","between"]:
			_fail(state.restore_error if not state.restore_error.is_empty() else "无法读取本地牌局。已保留原存档，请检查游戏版本。")
			return null
	return state

func enter() -> bool:
	error = ""
	if room.get("status") != "waiting":
		return _fail("请先返回人机房间。")
	var state := _restore()
	if state == null:
		return false
	if _saved.is_empty():
		state.start(NAMES,room.character!=0,room.bot_level)
	elif state.stage!="characters":
		_show(state,null,_saved.rev,room.members[0].points)
		return true
	# Resolve a fresh local pick (or a legacy save paused on selection) before
	# the first checkpoint. The shared referee still assigns the other seats.
	if state.stage=="characters" and not state.game.characters[0]:
		if not state.move(0,{"op":"character","value":preferred_character}):
			return _fail("无法使用当前角色，请返回主菜单重新选择。")
	return _advance(state)

func play(action: Dictionary, rev: int) -> bool:
	error = ""
	if room.get("status") != "playing" or rev != room.rev or not action.has("op"):
		return _fail("牌局已更新，请重新操作。")
	var state := _restore()
	if state == null:
		return false
	if not state.move(0,action):
		return _fail("该操作不符合当前牌局规则。")
	return _advance(state)

func _advance(state: LocalState) -> bool:
	var result := state.run_bots(BOTS)
	if result.has("error"):
		return _fail(result.error)
	var rev: int = room.rev
	var points: int = room.members[0].points
	if state.stage == "finished":
		var receipt := store.settle_hex(_saved.match_id,rev,state.history)
		if receipt.is_empty():
			return _fail(store.error)
		points = receipt.balance
		_saved = {}
	else:
		var id: String = Store.new_id() if _saved.is_empty() else _saved.match_id
		var checkpoint := state.save()
		if not store.save_hex(id,rev,checkpoint):
			return _fail(store.error)
		_saved = {"match_id":id,"rev":rev+1,"state":checkpoint}
	_show(state,result.pending,rev+1,points)
	return true

func _show(state: LocalState, pending: Variant, rev: int, points: int) -> void:
	var next := _room(points,rev)
	next.status = "finished" if state.stage == "finished" else "playing"
	next.game = state.view(0,pending)
	for event in next.game.events:
		event.rev = rev
	room = next

func end_early() -> bool:
	error = ""
	if _saved.is_empty():
		return _fail("当前没有进行中的海克斯对局。")
	var state := _restore()
	if state == null:
		return false
	# A preference read failure must not look like a failed settlement after commit.
	var lobby := _room(0,0)
	if not _new_options(lobby):
		return false
	var receipt := store.settle_hex(_saved.match_id,_saved.rev,state.history)
	if receipt.is_empty():
		return _fail(store.error)
	_saved = {}
	room = lobby
	room.members[0].points = receipt.balance
	room.ended_hands = state.history.size()
	room.net = receipt.net
	return true
