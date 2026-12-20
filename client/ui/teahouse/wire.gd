extends Node

# Side channels have their own requests. They never cancel an action or replace a board.
signal watch_update(payload: Dictionary)
signal watch_error(reason: String, terminal: bool)
signal directory_changed
signal presence_changed
signal feed_changed
signal inbox_changed
signal sent(payload: Dictionary, ok: bool)
signal detail(route: String, response: Dictionary)
signal hint(text: String)

const Cards = preload("res://game/augments.gd")
var session
var rooms := []
var listed := false
var watching := ""
var observed_rev := -1
var poll_watch := 0.0
var online := 0
var ping := -1
var time_offset := 0
var inbox := {"world":0,"room":0,"private":0,"threads":[]}
var channel := {}
var messages := []
var drafts := {}
var pending := {}
var clock := 0.0
var due := {"pulse":0.0,"lobby":0.0,"feed":0.0}
var read_upto := 0
var seen_upto := 0
var sticker_pack := 0
var sent_invites := {}
var world_alerts := true
var friend_alerts := true

func _process(delta: float) -> void:
	if session == null or session.token.is_empty() or session.data.is_empty():
		return
	clock += delta
	if clock >= due.pulse:
		_start("pulse",{"modset":Cards.signature})
		due.pulse = clock+10.0
	if not watching.is_empty() and clock>=poll_watch:
		_start("watch",{"code":watching,"rev":observed_rev})
		poll_watch = clock+1.25
	if watching.is_empty() and clock >= due.lobby and session.data.get("room")==null:
		_start("lobby",{"modset":Cards.signature})
		due.lobby = clock+3.0
	if clock >= due.feed:
		var body := channel.duplicate()
		if not messages.is_empty():
			body.after = int(messages.back().id)
			if channel.get("channel")=="world":
				for m in messages:
					if m.get("recruit")!=null:
						body.first_ad = int(m.id)
						break
			if read_upto < seen_upto:
				body.ack = seen_upto
		_start("feed",body)
		due.feed = clock+(2.6 if channel.is_empty() else 1.2)

func now() -> int:
	return int(Time.get_unix_time_from_system())+time_offset

func _start(route: String, body: Dictionary) -> bool:
	if pending.has(route) or not is_inside_tree() or session.token.is_empty():
		return false
	var api := HTTPRequest.new()
	add_child(api)
	pending[route] = api
	api.timeout = 12.0
	api.max_redirects = 0
	var headers := PackedStringArray(["Content-Type: application/json","Authorization: Bearer "+session.token])
	api.request_completed.connect(_response.bind(route,body,Time.get_ticks_msec(),api),CONNECT_ONE_SHOT)
	if api.request(session.endpoint+"/api/"+route,headers,HTTPClient.METHOD_POST,JSON.stringify(body)) != OK:
		_response(HTTPRequest.RESULT_CANT_CONNECT,0,PackedStringArray(),PackedByteArray(),route,body,Time.get_ticks_msec(),api)
		return false
	return true

func _response(result: int, status: int, _headers: PackedStringArray, bytes: PackedByteArray, route: String, body: Dictionary, started: int, source: HTTPRequest) -> void:
	if pending.get(route)!=source: return
	source.queue_free()
	pending.erase(route)
	if not is_inside_tree():
		return
	if route=="feed" and not _same_channel(body):
		due.feed = 0.0
		return
	var reply = JSON.parse_string(bytes.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS else null
	if status!=200 or not reply is Dictionary:
		var reason: String = reply.get("error","请求失败") if reply is Dictionary else "网络暂不可用，请稍后重试"
		if route=="watch":
			watch_error.emit(reason,status in [400,401,403,404,410])
		elif route=="pulse":
			ping = -1
			presence_changed.emit()
		elif route=="feed" and status==403:
			listen({})
			hint.emit(reason)
		elif route not in ["lobby","feed"]:
			if route=="send":
				sent.emit(body,false)
			hint.emit(reason)
		elif route=="lobby" and not listed:
			hint.emit("房间列表加载失败，正在重试")
		return
	match route:
		"watch":
			if reply.code==watching:
				observed_rev = int(reply.rev)
				watch_update.emit(reply)
		"pulse":
			online = int(reply.online)
			ping = Time.get_ticks_msec()-started
			time_offset = int(reply.now)-int(Time.get_unix_time_from_system())
			presence_changed.emit()
		"lobby":
			if not listed or rooms != reply.rooms:
				listed = true
				rooms = reply.rooms
				directory_changed.emit()
		"feed":
			read_upto = maxi(read_upto,int(body.get("ack",0)))
			if inbox != reply.unread:
				inbox = reply.unread
				inbox_changed.emit()
			if body.has("first_ad"):
				var live := {}
				for advert in reply.get("live",[]):
					live[int(advert.id)] = int(advert.taken)
				var changed := false
				for m in messages:
					if m.get("recruit")==null: continue
					var taken: int = live.get(int(m.id),0)
					if taken!=m.taken:
						m.taken = taken
						if not taken: m.recruit = null
						changed = true
				if changed: feed_changed.emit()
			if not reply.messages.is_empty():
				messages.append_array(reply.messages)
				if messages.size()>100:
					messages = messages.slice(-100)
				feed_changed.emit()
		"send","recruit":
			if route=="send":
				var key := conversation(body)
				if body.has("text") and drafts.get(key,"")==body.text:
					drafts.erase(key)
				sent.emit(body,true)
			else:
				hint.emit("招募已发到全服频道")
			due.feed = 0.0
		"report":
			hint.emit("举报已提交给管理员")
		_:
			detail.emit(route,reply)

func observe(code: String) -> void:
	if pending.has("watch"):
		var api: HTTPRequest = pending.watch
		pending.erase("watch")
		api.cancel_request()
		api.queue_free()
	watching = code
	observed_rev = -1
	poll_watch = 0.0
	if code.is_empty(): refresh_rooms()

func refresh_rooms() -> void:
	due.lobby = 0.0

func listen(value: Dictionary, reload := false) -> void:
	if value==channel and not reload:
		return
	channel = value.duplicate()
	messages = []
	read_upto = 0
	seen_upto = 0
	if pending.has("feed"):
		var api: HTTPRequest = pending.feed
		api.cancel_request()
		api.queue_free()
		pending.erase("feed")
	due.feed = 0.0
	feed_changed.emit()

static func conversation(body: Dictionary) -> String:
	match body.get("channel",""):
		"world": return "world"
		"private": return "private/"+str(body.get("name",""))
		"room": return "room/"+str(body.get("code",""))
	return ""

func _same_channel(body: Dictionary) -> bool:
	return conversation(body)==conversation(channel)

func send(extra: Dictionary) -> void:
	if channel.is_empty():
		return
	var body := channel.duplicate()
	body.merge(extra)
	body.nonce = Crypto.new().generate_random_bytes(12).hex_encode()
	if not _start("send",body):
		hint.emit("正在发送，请稍候")

func recruit(code: String) -> void:
	_start("recruit",{"code":code,"channel":"world","nonce":Crypto.new().generate_random_bytes(12).hex_encode()})

func report(source: Dictionary, id: int) -> void:
	var body := source.duplicate()
	body.id = id
	_start("report",body)

func inspect(route: String, payload := {}) -> void:
	if not _start(route,payload):
		hint.emit("正在查询，请稍候")
