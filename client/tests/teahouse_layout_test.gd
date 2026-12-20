extends SceneTree

# Synthetic viewport events only. This test never drives an operating-system cursor.
const Online = preload("res://ui/online.gd")
const Phone = preload("res://ui/phone.gd")
var failures := 0
var view: Online
var prefix := ""

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ",prefix,": ",why)

func settle() -> void:
	for i in 5:
		await process_frame

func tap(parent: Node, caption: String) -> void:
	for item in parent.find_children("*","Button",true,false):
		if item.text!=caption or not item.is_visible_in_tree():
			continue
		check(not item.disabled,"disabled "+caption)
		for down in [true,false]:
			var event := InputEventMouseButton.new()
			event.position = item.get_global_rect().get_center()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = down
			root.push_input(event,true)
		return
	check(false,"missing "+caption)

func bounds(base: Control) -> void:
	var safe := Phone.bounds().grow(2)
	var inverse := view.get_global_transform().affine_inverse()
	for c in base.find_children("*","Control",true,false):
		if not (c is BaseButton or c is LineEdit) or not c.is_visible_in_tree() or c.get_parent() is LineEdit:
			continue
		var visible: Rect2 = inverse*c.get_global_transform()*Rect2(Vector2.ZERO,c.size)
		var parent: Node = c.get_parent()
		while parent!=view and parent!=null:
			if parent is ScrollContainer:
				visible = visible.intersection(inverse*parent.get_global_rect())
			parent = parent.get_parent()
		if not visible.has_area(): continue
		check(safe.encloses(visible),"outside safe area "+str(c)+" "+str(visible))
		if Phone.active: check(c.size.y>=70,"small tap area "+str(c)+" "+str(c.size))

func capture(label: String, target: Control) -> void:
	await settle()
	bounds(target)
	if DisplayServer.get_name()=="headless" or not OS.get_cmdline_user_args().has("--captures"):
		return
	await create_timer(0.22).timeout
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path("res://../build/teahouse/")
	DirAccess.make_dir_recursive_absolute(path)
	root.get_texture().get_image().save_png(path+prefix+"-"+label+".png")

func _lobby_data() -> Dictionary:
	var names := ["听雨","白砚","小满","十里青山","阿竹","春日安好","梅花","湖畔的灯","东山"]
	var friends := []
	for i in names.size():
		friends.append({"name":names[i],"avatar":i+1,"presence":["idle","waiting","playing","offline"][mini(i,3)],
			"accepted":1,"outgoing":0,"points":584-i*83,"room_code":null})
	return JSON.parse_string(JSON.stringify({"user":{"name":"青竹","avatar":0,"points":1260,"quiet":0},
		"lobby_api":1,"watch_api":1,"auto_play_api":1,"friends":friends,"room":null,"blocked":[],"challenges":[]}))

func _run() -> void:
	for dims in [Vector2i(1280,800),Vector2i(960,720),Vector2i(1280,720),Vector2i(1440,720),Vector2i(1600,720),Vector2i(1680,720)]:
		Phone.active = dims.y==720
		root.size = dims
		prefix = "touch-%d" % dims.x if Phone.active else "desktop"
		await settle()
		await _exercise()
		print(prefix," completed")
	print("Teahouse layouts: ",failures," failures.")
	quit(1 if failures else 0)

func _exercise() -> void:
	view = Online.new()
	view.endpoint = "http://127.0.0.1:1"
	root.add_child(view)
	view.interval.stop()
	await capture("login",view)
	tap(view,"换服  ·  127.0.0.1:1")
	check(view.configuring,"switch server from login")
	await capture("server",view)
	view._back()
	check(not view.configuring,"server back returns to login")
	var state := _lobby_data()
	view.data = state
	view.render()
	var hub = view.hub
	var wire = view.wire
	wire.listed = true
	wire.online = 28
	wire.ping = 43
	wire.presence_changed.emit()
	var titles := ["听雨小阁","好友切磋","湖畔对弈","朋友一起打麻将真的很好玩欢迎你来","山中雅集","周末小聚"]
	for i in titles.size():
		wire.rooms.append({"code":str(582716+i*1261),"host":state.friends[i].name,"title":titles[i],
			"locked":i==1,"bots":i%3,"friend":i==0,"online":true,"avatar":i+1,"compatible":true,
			"modded":i==1,"characters":i%2==0,"bot_level":i%2,"taken":[3,2,4,1,2,3][i],
			"status":"playing" if i==2 else "waiting","allow_watch":i==2,"auto_play":i in [1,2],"hand":3,"removed":false})
	wire.directory_changed.emit()
	if not Phone.active:
		wire.messages = [{"id":1,"name":"听雨","kind":"text","created":1700000000,"text":"三缺一，有没有人来？","avatar":1},
			{"id":2,"name":"小满","kind":"text","created":1700000015,"text":"等我一下，马上到！","avatar":3}]
		wire.feed_changed.emit()
	await capture("lobby",hub)
	tap(hub.lobby,"观战")
	await settle()
	check(hub.dialog=="watch" and wire.watching==wire.rooms[2].code,"open from directory")
	var public_view := {"code":wire.watching,"title":titles[2],"rev":12,"players":[],
		"table":{"stage":"play","number":3,"total_hands":5,"scores":[46,-18,-2,-26],"dealer":0,
			"wall":41,"turn":1,"last_river_seat":0,"wildcard":2,"rivers":[[4,9,15,1,3,24,20,5,29,1,32,24,15,5,12,8],
			[31,12,1,12,4,8,19,22,20,23,31,14,31],[9,15,18,0,7,33,1,16,2,8,4],[7,1,30,20,21,24,27,19,17,16,14,28]],
			"melds":[[[6,6,6]],[[2,3,4],[-1,-1,-1,-1]],[],[[16,16,16]]]}}
	for i in 4:
		public_view.players.append({"name":state.friends[i].name,"avatar":i+1,"is_bot":false})
	wire.watch_update.emit(JSON.parse_string(JSON.stringify(public_view)))
	await capture("watch",hub.pane)
	wire.watch_update.emit({"code":wire.watching,"rev":12})
	check(hub.spectator.table.wall==41,"preserve known spectator state")
	tap(hub.pane,"退出观战")
	check(wire.watching=="" and hub.dialog=="","watch session stops")
	tap(hub.lobby,"好友房")
	check(hub.lobby.rows.get_child_count()==1,"filter by friend")
	tap(hub.lobby,"全部")
	check(hub.lobby.rows.get_child_count()==6,"reset filters")
	hub.lobby.search.text = "听雨"
	hub.lobby.search.text_changed.emit("听雨")
	hub.lobby.search.grab_focus()
	wire.directory_changed.emit()
	check(hub.lobby.rows.get_child_count()==1 and hub.lobby.search.has_focus(),"refresh preserves search")
	tap(hub.lobby,"创建房间")
	await settle()
	check(hub.dialog=="settings","create dialog opens")
	if hub.dialog!="settings":
		view.free()
		return
	check(not hub.form.options.auto_play,"no implicit delegation")
	tap(hub.form,"托管 · 关")
	tap(hub.form,"观战 · 关")
	check(hub.form.options.allow_watch,"explicit watch opt in")
	tap(hub.form,"私人 · 不列出")
	check(not hub.form.options.allow_watch and hub.form.options.auto_play,"private disables spectators only")
	tap(hub.form,"困难")
	tap(hub.form,"开启")
	check(hub.form.options.private and hub.form.options.bot_level and hub.form.options.characters,"form toggles")
	await capture("create",hub.pane)
	hub.close()
	tap(hub.lobby,"房间码加入")
	await settle()
	var input: LineEdit = hub.pane.find_children("*","LineEdit",true,false)[0]
	check(input.max_length==6 and input.virtual_keyboard_type==LineEdit.KEYBOARD_TYPE_NUMBER,"numeric room code")
	hub.close()
	hub.join("111111",true)
	check(hub.pane.find_children("*","LineEdit",true,false)[0].secret,"room password masked")
	hub.close()
	hub.people_window(0)
	await capture("friends",hub.pane)
	hub.close()
	state = state.duplicate(true)
	state.challenges = [{"name":"听雨","avatar":1,"code":"582716","invitation":"abc","expires":wire.now()+60,
		"taken":3,"locked":true,"title":"听雨小阁","modded":false}]
	view.data = state
	view.render()
	check(hub.dialog=="invite","invitation displayed")
	await capture("invitation",hub.pane)
	hub.close()
	state = state.duplicate(true)
	var room := {"code":"582716","title":"听雨小阁","locked":true,"private":false,"characters":true,
		"managed":true,"auto_play":true,"bot_level":0,"seat":0,"host_seat":0,"members":[],"rev":3,"status":"waiting"}
	for i in 3:
		room.members.append({"seat":i,"uid":i+1,"is_bot":false,"name":["青竹","听雨","小满"][i],
			"avatar":[0,1,3][i],"points":[1260,584,418][i],"online":true,"ready":i!=2})
	state.room = room
	state.challenges = []
	view.data = JSON.parse_string(JSON.stringify(state))
	view.render()
	hub = view.hub
	if hub.chat:
		wire.messages = [{"id":1,"name":"茶楼","kind":"system","text":"听雨 加入了房间","avatar":0},
			{"id":2,"name":"小满","kind":"text","text":"再等一个人就可以开始了。","avatar":3},
			{"id":3,"name":"听雨","kind":"sticker","text":"12","avatar":1},
			{"id":4,"name":"青竹","kind":"text","created":1700000000,"text":"好呀，我邀请一下好友。","avatar":0}]
		wire.feed_changed.emit()
	await capture("waiting",hub)
	var with_bot: Dictionary = state.duplicate(true)
	with_bot.room.members.append({"seat":3,"is_bot":true,"name":"人机 4","online":true,"ready":true})
	for level in [0,1]:
		with_bot.room.bot_level = level
		view.data = JSON.parse_string(JSON.stringify(with_bot))
		view.render()
		var expected := "人机 4·一般" if not level else "人机 4·困难"
		check(hub.waiting.find_children("*","Label",true,false).any(func(l):return l.text==expected),"bot label follows room settings")
	view.data = JSON.parse_string(JSON.stringify(state))
	view.render()
	tap(hub.waiting,"邀请好友")
	await settle()
	check(hub.dialog=="people" and hub.drawer.inviting,"invite by touch")
	hub.close()
	tap(hub.waiting,"设置")
	await settle()
	check(hub.form.edit and hub.form.locked,"edit locked room")
	tap(hub.form,"移除密码")
	check(hub.form.clear_pin and not hub.form.password.editable,"clear password only on demand")
	hub.close()
	tap(hub.heading_row,"聊天")
	await settle()
	check(hub.expanded!=null,"expand chat")
	hub.expanded.input.text = "没有打完的草稿"
	hub.expanded.input.text_changed.emit(hub.expanded.input.text)
	tap(hub.expanded,"全服")
	tap(hub.expanded,"房间")
	check(hub.expanded.input.text=="没有打完的草稿","draft retained across tabs")
	wire.messages = [{"id":1,"name":"青竹","kind":"text","text":"竹间茶楼".repeat(40)}]
	wire.feed_changed.emit()
	await capture("messages",hub.pane)
	for i in range(2,42):
		wire.messages.append({"id":i,"name":"阿竹","kind":"text","avatar":5,"text":"大家好！","created":1700000000})
	wire.feed_changed.emit()
	await settle()
	check(hub.expanded._at_bottom() and wire.seen_upto==41,"latest messages visible and acknowledged")
	if Phone.active:
		var expanded = hub.expanded
		var full: float = expanded.size.y
		var old_height: float = expanded.rows.get_parent().size.y
		expanded.input.grab_focus()
		expanded.fit_keyboard(338)
		await settle()
		check(expanded.size.y<=338 and expanded.input.get_rect().end.y<338 and expanded.send_button.get_rect().end.y<338,"composer above keyboard")
		check(expanded.rows.get_parent().size.y<old_height and expanded._at_bottom(),"keyboard keeps recent messages visible")
		check(expanded.input.has_focus() and expanded.input.text=="没有打完的草稿","keyboard preserves draft and focus")
		expanded.fit_keyboard(INF)
		await settle()
		check(expanded.size.y==full and expanded.rows.get_parent().size.y==old_height,"full chat restored")
		expanded.input.release_focus()
	hub.expanded.bar.value = 0
	if Phone.active:
		hub.expanded.fit_keyboard(338)
		await settle()
		check(hub.expanded.bar.value==0,"keyboard keeps reading position")
		hub.expanded.fit_keyboard(INF)
		await settle()
	wire.messages.append({"id":42,"name":"小满","kind":"sticker","avatar":3,"text":"21"})
	wire.feed_changed.emit()
	await settle()
	check(hub.expanded.bar.value==0 and wire.seen_upto==41 and hub.expanded.latest.visible,"no forced jump or premature read")
	tap(hub.expanded,"新消息 ↓")
	await settle()
	check(hub.expanded._at_bottom() and wire.seen_upto==42,"jump to unread")
	hub.emotes()
	await capture("stickers",hub.pane)
	tap(hub.pane,"四方牌友")
	check(wire.sticker_pack==1,"character sticker pack")
	await capture("characters",hub.pane)
	tap(hub.pane,"返回聊天")
	check(hub.expanded.input.text=="没有打完的草稿","stickers preserve draft")
	wire.inbox.private = 1
	wire.inbox.threads = [{"name":"小满","avatar":3,"unread":1}]
	wire.inbox_changed.emit()
	tap(hub.expanded,"私聊 1")
	check(hub.drawer!=null and hub.drawer.tab==1,"unread direct messages open the inbox")
	hub.close()
	view.free()
	await process_frame
