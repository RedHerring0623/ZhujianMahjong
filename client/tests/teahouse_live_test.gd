extends SceneTree

# server/test_teahouse_ui.py provides the accounts and a disposable loopback server.
const Online = preload("res://ui/online.gd")
var page: Online
var peer: Online
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, reason: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",reason)

func _await_condition(checker: Callable, reason: String) -> void:
	var start := Time.get_ticks_msec()
	while not checker.call():
		await process_frame
		if Time.get_ticks_msec()-start>5500:
			check(false,"timeout: "+reason)
			quit(1)
			return
	await process_frame

func _button(parent: Node, caption: String) -> Button:
	for b in parent.find_children("*","Button",true,false):
		if b.text==caption and b.is_visible_in_tree(): return b
	printerr("Missing button ",caption)
	quit(1)
	return null

func _click(parent: Node, text: String) -> void:
	var b := _button(parent,text)
	if not b: return
	check(not b.disabled,"disabled "+text)
	b.pressed.emit()

func _connect_as(key: String) -> Online:
	var view := Online.new()
	view.endpoint = OS.get_cmdline_user_args()[0]
	root.add_child(view)
	view.interval.stop()
	view.token = OS.get_environment(key)
	view.request("state")
	return view

func _settle(client: Online) -> void:
	await _await_condition(func(): return client.pending.is_empty(),"HTTP reply "+client.pending)
	await process_frame

func _refresh(client: Online) -> void:
	client.request("state")
	await _settle(client)

func _run() -> void:
	page = _connect_as("TEST_ACCOUNT")
	await _settle(page)
	if OS.get_cmdline_user_args().has("claim"):
		await _claim_while_chatting()
	else:
		await _lobby()
	page.free()
	peer.free()
	await process_frame
	print("Live teahouse: ",failures," failures")
	quit(1 if failures else 0)

func _claim_while_chatting() -> void:
	peer = _connect_as("TEST_HOST")
	await _settle(peer)
	var hub = page.hub
	var board = page.board
	await _await_condition(func(): return board.motion.actions_ready() and peer.board.motion.actions_ready(),"deal")
	check(not board.has_action(),"waiting for another seat")
	hub.open_chat({})
	var draft := "等我应完这张牌"
	hub.expanded.input.text = draft
	hub.expanded.input.text_changed.emit(draft)
	hub.expanded.input.grab_focus()
	var original := page.endpoint
	page.endpoint = original+"/offline"
	await _refresh(page)
	check(page.notice.text.contains("重连") and page.board==board,"connection interruption preserves table")
	page.endpoint = original
	await _refresh(page)
	check(page.notice.text=="" and hub.expanded.input.text==draft,"reconnect keeps draft")
	peer.hub.act("move",{"action":{"op":"discard","value":4}})
	await _settle(peer)
	await _refresh(page)
	await _await_condition(func(): return board.has_action() and hub.dialog=="","collapse for claim")
	check(board.g.claims.any(func(c):return c.kind=="pung"),"pung offered")
	hub.open_chat({})
	check(hub.expanded.input.text==draft,"claim preserved chat draft")
	hub.close()
	hub.act("move",{"action":{"op":"claim","value":0}})
	await _settle(page)
	await _await_condition(func(): return board.has_action() and board.g.claims.is_empty(),"player's draw after passing")
	check(int(board.g.actor)==1 and page.board==board,"draw advances without resetting board")

func _lobby() -> void:
	var wire = page.wire
	var hub = page.hub
	await _await_condition(func(): return wire.listed and wire.online>0 and wire.messages.size()>0,"directory, presence, chat")
	check(wire.rooms.size()==2 and wire.online==4,"private rooms hidden from directory")
	check(hub.dialog=="invite" and hub.last_invite.name=="茶客1","invitation arrived")
	check(wire.messages.back().text=="来喝茶","loaded public history")
	_click(hub.pane,"接受邀请")
	check(hub.dialog=="password","invitation honors room password")
	var pin: LineEdit = hub.pane.find_children("*","LineEdit",true,false)[0]
	pin.text = "1234"
	_click(hub.pane,"确认加入")
	await _settle(page)
	check(hub.dialog=="password" and hub.toast.text.contains("错误"),"password error is recoverable")
	pin.text = "7788"
	_click(hub.pane,"确认加入")
	await _settle(page)
	hub = page.hub
	check(hub.room.host=="茶客1" and hub.room.locked,"host and lock on entry")
	_click(hub.waiting,"准备")
	await _settle(page)
	check(page.data.room.members[1].ready,"ready through UI")
	peer = _connect_as("TEST_HOST")
	await _settle(peer)
	var input: LineEdit = hub.chat.input
	input.text = "草稿"
	input.text_changed.emit(input.text)
	input.grab_focus()
	peer.hub.act("add_bot")
	await _settle(peer)
	await _refresh(page)
	check(input.has_focus() and input.text=="草稿" and page.hub==hub,"room polling preserves chat draft and focus")
	peer.hub.edit()
	_click(peer.hub.form,"困难")
	_click(peer.hub.form,"托管 · 关")
	_click(peer.hub.pane,"保存设置")
	await _settle(peer)
	await _refresh(page)
	check(not page.data.room.members[1].ready and int(page.data.room.bot_level)==1,"settings reset readiness")
	check(page.data.room.auto_play,"all seats receive auto play setting")
	hub.act("ready",{"ready":true})
	await _settle(page)
	await _refresh(peer)
	peer.hub.act("add_bot")
	await _settle(peer)
	_click(peer.hub.waiting,"开始五局对战")
	await _settle(peer)
	await _refresh(page)
	check(page.board.g.stage=="draft","live HTTP board")
	var board = page.board
	var draft = board.draft_panel
	page.hub.open_chat({})
	page.hub.emotes()
	var stickers := page.hub.pane.find_children("*","Button",true,false)
	for b in stickers:
		if b.accessibility_name=="喝茶":
			b.pressed.emit()
			break
	await _await_condition(func(): return wire.messages.any(func(m): return m.kind=="sticker"),"table stickers")
	page.hub.emotes()
	_click(page.hub.pane,"四方牌友")
	for b in page.hub.pane.find_children("*","Button",true,false):
		if b.accessibility_name=="精彩":
			b.pressed.emit()
			break
	await _await_condition(func(): return wire.messages.any(func(m): return m.kind=="sticker" and m.text=="31"),"character sticker")
	await _refresh(page)
	check(board==page.board and draft==page.board.draft_panel,"chat never resets draft")
	page.hub.close()
	peer._end_match()
	await _settle(peer)
	await _refresh(page)
	check(page.hub.room.status=="waiting","early end returns to original room")
	page.hub.leave_room()
	_click(page.hub.pane,"离开房间")
	await _settle(page)
	hub = page.hub
	hub.private_chat("茶客1")
	hub.expanded.input.text = "等会儿一起玩！"
	hub.expanded.input.text_changed.emit(hub.expanded.input.text)
	_click(hub.expanded,"发送")
	await _await_condition(func(): return not wire.messages.is_empty() and wire.messages.back().text=="等会儿一起玩！","DM")
	hub.close()
	hub.profile("茶客0")
	await _await_condition(func(): return hub.pane.find_children("*","Button",true,false).size()>2,"profile response")
	_click(hub.pane,"更换头像")
	for b in hub.pane.find_children("*","Button",true,false):
		if b.accessibility_name=="锦鲤":
			b.pressed.emit()
			break
	await _settle(page)
	check(page.data.user.avatar==3,"avatar changed")
	hub.create()
	hub.form.title.text = "雅间"
	hub.form.password.text = "4321"
	_click(hub.form,"私人 · 不列出")
	_click(hub.form,"开启")
	_click(hub.form,"创建房间")
	await _settle(page)
	hub = page.hub
	check(hub.room.private and hub.room.locked and hub.room.characters,"creation choices")
	for i in range(3):
		_click(hub.waiting,"添加人机")
		await _settle(page)
	_click(hub.waiting,"开始五局对战")
	await _settle(page)
	check(page.board.g.stage=="characters","one human with 3 bots")
	page._end_match()
	await _settle(page)
	page.hub.confirm_disband()
	_click(page.hub.pane,"确认解散")
	await _settle(page)
	check(page.hub.room.is_empty(),"back in lobby")
	await _observe_public_game()

func _observe_public_game() -> void:
	await _refresh(peer)
	peer.hub.edit()
	_click(peer.hub.form,"移除密码")
	_click(peer.hub.form,"观战 · 关")
	_click(peer.hub.pane,"保存设置")
	await _settle(peer)
	check(peer.hub.room.allow_watch and not peer.hub.room.locked,"host allows watching")
	_click(peer.hub.waiting,"添加人机")
	await _settle(peer)
	_click(peer.hub.waiting,"开始五局对战")
	await _settle(peer)
	var wire = page.wire
	var hub = page.hub
	wire.refresh_rooms()
	await _await_condition(func(): return wire.rooms.any(func(r): return r.get("allow_watch") and r.status=="playing"),"playable room with spectators")
	_click(hub.lobby,"观战")
	await _await_condition(func(): return hub.spectator!=null and hub.spectator.table.get("stage")=="draft","watch draft")
	check(not hub.spectator.table.has("offers") and page.board==null,"no private seat or offers")
	var first_offer := int(peer.board.g.offers[0])
	peer.hub.act("move",{"action":{"op":"pick","value":first_offer}})
	await _settle(peer)
	await _await_condition(func(): return hub.spectator.table.get("stage")=="play","observe play")
	check(hub.spectator.table.rivers==peer.board.room.game.rivers,"public rivers")
	check(not hub.spectator.table.has("hand") and not hub.spectator.table.has("events"),"no private material")
	peer._end_match()
	await _settle(peer)
	await _await_condition(func(): return wire.watching=="" and hub.dialog=="","spectator exits on match end")
