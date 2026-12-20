extends "res://ui/menu_style.gd"

const Board = preload("res://ui/online_board.gd")
const Cards = preload("res://game/augments.gd")
var api: HTTPRequest
var interval := Timer.new()
var page := Control.new()
var notice := Label.new()
var endpoint: String = ProjectSettings.get_setting("online/server_url", "http://127.0.0.1:8080")
var token := ""
var pending := ""
var account := ""
var secret := ""
const LOGIN_STORE := &"MahjongLoginStore"
var remember_login := false
var submitted_login := {}
var invite := ""
var friend_name := ""
var room_code := ""
var characters_for_room := ""
var hard_bots_for_room := ""
var data := {}
var registering := false
var board: Board
var end_button: Button
const Scenery = preload("res://ui/teahouse/scenery.gd")
const Login = preload("res://ui/teahouse/login.gd")
const Address = preload("res://ui/teahouse/address.gd")
var default_endpoint := ""
var server_file := Address.PATH
var configuring := false
const Hub = preload("res://ui/teahouse/hub.gd")
const Wire = preload("res://ui/teahouse/wire.gd")
var wire: Wire
var hub: Hub
var landscape := Scenery.new()
var phone_panels: Array[Rect2] = []

func _ready() -> void:
	super()
	Cards.load_mods()
	landscape.show_behind_parent = true
	add_child(landscape)
	default_endpoint = endpoint.strip_edges().trim_suffix("/")
	endpoint = Address.read(server_file,default_endpoint)
	_restore_login()
	add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(notice)
	place(notice,90,854,900,38)
	notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	notice.add_theme_color_override("font_outline_color",Ink.SHADE)
	notice.add_theme_constant_override("outline_size",7)
	notice.add_theme_color_override("font_color",Art.GOLD)
	interval.wait_time = 0.8
	interval.timeout.connect(func():
		if not token.is_empty() and pending.is_empty(): request("state"))
	add_child(interval)
	interval.start()
	set_process(Phone.active and DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD))
	if Phone.active:
		Phone.mount(self,_layout_phone,_back)
	else:
		render()

func _layout_phone() -> void:
	var safe := Phone.bounds().grow(-40)
	var width := (safe.size.x-28)/2
	phone_panels = [Rect2(safe.position.x+32,75,746,738),
		Rect2(safe.position.x,124,width,700),Rect2(safe.end.x-width,124,width,700)]
	notice.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if is_instance_valid(board):
		_place_phone_notice(board.room)
		place(end_button,Phone.bounds().end.x-168,9,141,72)
		board.refresh()
	else:
		if is_instance_valid(hub):
			clear_page()
		render()

func _place_phone_notice(room) -> void:
	# The bottom of an active table is occupied by the hand or carry-over tiles.
	if room != null and room.has("game") and room.game.stage not in ["characters","draft"]:
		notice.max_lines_visible = 2
		notice.add_theme_font_size_override("font_size",24)
		place(notice,854,7,165+Phone.extra,76)
	else:
		var safe := Phone.bounds().grow(-40)
		notice.max_lines_visible = 1
		notice.add_theme_font_size_override("font_size",27)
		place(notice,safe.position.x,831,safe.size.x,57)

func _process(_delta: float) -> void:
	# Android keyboards have different heights in landscape. Pan only the form,
	# keeping its logical coordinates and the current focus/selection intact.
	var target: Control = page
	if is_instance_valid(hub) and is_instance_valid(hub.layer):
		target = hub.layer
		page.position.y = 0
	elif is_instance_valid(board):
		return
	var origin := Phone.screen.position.y if target!=page else 0.0
	var shift := origin
	var keyboard := DisplayServer.virtual_keyboard_get_height()
	var field := get_viewport().gui_get_focus_owner()
	var top := DisplayServer.window_get_size().y-keyboard
	if is_instance_valid(hub):
		for panel in [hub.chat,hub.expanded]:
			if not is_instance_valid(panel): continue
			var available := INF
			if keyboard > 0 and field==panel.input:
				var screen: Transform2D = get_viewport().get_screen_transform()*panel.get_global_transform_with_canvas()
				available = (top-screen.origin.y)/screen.y.y + target.position.y-origin
			panel.fit_keyboard(available)
	if keyboard > 0 and field is LineEdit:
		var to_pixels := get_viewport().get_screen_transform()*field.get_global_transform_with_canvas()
		var bottom := (to_pixels*Vector2(0,field.size.y+26)).y
		shift = minf(origin,target.position.y+(top-bottom)/to_pixels.y.y)
	if absf(shift-target.position.y)>0.5:
		target.position.y = shift
		queue_redraw()

func _menu() -> void:
	get_tree().change_scene_to_file("res://menu.tscn")

func _unhandled_key_input(event: InputEvent) -> void:
	if not Phone.active and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
		if configuring:
			configure_server(false)
			get_viewport().set_input_as_handled()
		elif is_instance_valid(hub) and hub.back():
			get_viewport().set_input_as_handled()

func _back() -> void:
	if configuring:
		configure_server(false)
		return
	if is_instance_valid(hub) and hub.back():
		return
	if is_instance_valid(board):
		if not board.cancel_action():
			_table_menu()
	elif registering and pending.is_empty():
		_toggle_registration()
	elif data.get("room") != null:
		Phone.dialog(self,"返回主菜单","座位将保留，重新登录后可以回到房间。",[["暂离房间",_menu]],"留在房间")
	else:
		_menu()

func _table_menu() -> void:
	Phone.close_dialog(board)
	var actions := [["暂离牌桌",_menu]]
	if is_instance_valid(hub):
		var unread := int(wire.inbox.room)+int(wire.inbox.private)
		actions.push_front(["聊天"+(" %d" % mini(99,unread) if unread else ""),hub.open_chat.bind({})])
	if board.room.get("can_end_match",false):
		actions.append(["提前结束对局",_confirm_end])
	Phone.dialog(self,"牌桌菜单","暂离会保留座位，重新登录就可以回来。",actions,"继续对局")

func _confirm_end() -> void:
	var message := "扩展房不计账户积分，所有玩家将回到本房间。" if board.room.has("modset") else "只结算已打完的局，所有玩家将回到本房间。"
	Phone.dialog(self,"提前结束对局",message,
		[["结束对局",_end_match]],"继续对局")

func _end_match() -> void:
	request("end_match",{"code":board.room.code,"rev":int(board.room.rev)})

func configure_server(editing: bool) -> void:
	if not pending.is_empty() or not token.is_empty(): return
	configuring = editing
	notice.text = ""
	render()

func select_server(value: String) -> void:
	if not configuring or not token.is_empty() or not pending.is_empty(): return
	if endpoint!=value:
		endpoint = value
		invite = ""
		submitted_login.clear()
		_restore_login()
	configure_server(false)

func _toggle_registration() -> void:
	if not pending.is_empty():
		return
	registering = not registering
	if registering:
		account = ""
		secret = ""
	else:
		_restore_login()
	notice.text = ""
	render()

func _draw() -> void:
	if data.is_empty() or is_instance_valid(hub):
		return
	if Phone.active:
		if is_instance_valid(board):
			draw_rect(Phone.screen,Ink.SHADE)
			return
		draw_rect(Phone.screen,Color("#032126c7"))
		draw_set_transform(page.position)
		Ink.panel(self,phone_panels[1])
		Ink.panel(self,phone_panels[2])
		return
	if is_instance_valid(board):
		draw_rect(Rect2(Vector2.ZERO,size),Ink.SHADE)
	else:
		draw_rect(Rect2(Vector2.ZERO,size),Color("#032126c7"))
		Ink.panel(self,Rect2(46,126,665,724))
		Ink.panel(self,Rect2(730,126,655,724))

func _restore_login() -> void:
	var saved: Dictionary = ClassDB.class_call_static(LOGIN_STORE,"read_login",endpoint) if not Phone.active and ClassDB.class_exists(LOGIN_STORE) else {}
	remember_login = not saved.is_empty()
	account = saved.get("name","")
	secret = saved.get("password","")

func _toggle_remember(enabled: bool, checkbox: CheckBox) -> void:
	if not enabled and not ClassDB.class_call_static(LOGIN_STORE,"forget_login",endpoint):
		checkbox.set_pressed_no_signal(remember_login)
		notice.text = "无法清除已记住的登录信息，请重试。"
		return
	remember_login = enabled

func request(route: String, payload := {}) -> void:
	if pending == "state" and route != "state":
		api.cancel_request()
		api.queue_free()
		pending = ""
	if not pending.is_empty():
		if route!="state" and is_instance_valid(hub): hub.hint("正在处理上一步，请稍候")
		return
	var headers := PackedStringArray(["Content-Type: application/json"])
	if not token.is_empty():
		headers.append("Authorization: Bearer "+token)
		payload = payload.duplicate()
		if data.get("lobby_api",0)==1:
			payload.lobby_api = 1
			var current = data.get("room")
			if route=="state" and current!=null and current.has("game"):
				payload.known_game = [current.code,int(current.seat),int(current.rev)]
		if not Cards.signature.is_empty():
			payload.modset = Cards.signature
	api = HTTPRequest.new()
	api.timeout = 12 if route=="state" else 30
	api.max_redirects = 0
	add_child(api)
	api.request_completed.connect(_completed.bind(api),CONNECT_ONE_SHOT)
	pending = route
	if route in ["login","register"]:
		notice.text = "正在连接服务器…"
	var err := api.request(endpoint+"/api/"+route,headers,HTTPClient.METHOD_POST,JSON.stringify(payload))
	if err != OK:
		api.queue_free()
		pending = ""
		notice.text = "无法连接，请检查服务器地址"
	elif route in ["login","register"]:
		submitted_login = {"name":payload.name.strip_edges(), "password":payload.password}

func _completed(result: int, status: int, headers: PackedStringArray, bytes: PackedByteArray, source: HTTPRequest) -> void:
	if source!=api: return
	api.queue_free()
	api = null
	_response(result,status,headers,bytes)

func _response(result: int, status: int, _headers: PackedStringArray, bytes: PackedByteArray) -> void:
	var route := pending
	pending = ""
	var credentials := submitted_login
	submitted_login = {}
	if result != HTTPRequest.RESULT_SUCCESS:
		notice.text = "连接中断。请检查服务器地址和网络" if token.is_empty() else "连接中断，正在尝试重连…"
		return
	var reply = JSON.parse_string(bytes.get_string_from_utf8())
	if not reply is Dictionary:
		notice.text = "服务器响应格式错误"
		return
	if status != 200:
		notice.text = reply.get("error","请求失败")
		if is_instance_valid(hub) and status!=401:
			hub.on_error(route,status,notice.text)
			notice.text = ""
		if status == 401 and not token.is_empty():
			token = ""
			data = {}
			_restore_login()
			render()
		elif status == 409:
			request("state")
		return
	if reply.has("token"):
		token = reply.token
		if remember_login and not credentials.is_empty():
			if not ClassDB.class_call_static(LOGIN_STORE,"save_login",endpoint,credentials.name,credentials.password):
				notice.text = "登录成功，但 Windows 未能保存登录信息。"
		secret = ""
		invite = ""
		registering = false
		request("state")
	elif route == "logout":
		token = ""
		data = {}
		_restore_login()
		notice.text = ""
		render()
	else:
		if route != "state" or notice.text in ["连接中断，正在尝试重连…","正在连接服务器…"]:
			notice.text = "邀请已发送" if route == "challenge" else ""
		if reply.get("room") is Dictionary and reply.room.get("same_game",false):
			var old = data.get("room")
			if old==null or not old.has("game") or old.code!=reply.room.code or old.rev!=reply.room.rev or old.seat!=reply.room.seat:
				# A changed identity must always get a fresh private view.
				return
			reply.room.erase("same_game")
			reply.room.game = old.game
		if data != reply:
			var previous = data.get("room")
			data = reply
			render()
			if previous is Dictionary and previous.get("status") == "playing" and room_returned_to_waiting(previous.code):
				var message := "扩展房已提前结束，不计账户积分。" if previous.has("modset") else "房主已提前结束对局，已完成的局已结算。"
				if is_instance_valid(hub): hub.hint(message)
				else: notice.text = message
			elif route=="state" and previous is Dictionary and data.get("room")==null and is_instance_valid(hub):
				hub.hint("房间已解散或你已离开该桌")
		if is_instance_valid(hub) and route!="state":
			notice.text = ""
			hub.on_success(route)
		if route == "state" and is_instance_valid(board):
			board.retry_unconfirmed_pick()

func room_returned_to_waiting(code: String) -> bool:
	var room = data.get("room")
	return room is Dictionary and room.code == code and room.status == "waiting"

func clear_page() -> void:
	Phone.close_dialog(self)
	page.position.y = 0
	for n in page.get_children():
		page.remove_child(n)
		n.queue_free()
	board = null
	hub = null

func _mount_hub(on_board: bool) -> void:
	hub = Hub.new()
	page.add_child(hub)
	hub.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hub.setup(self,wire,on_board)

func input_row(parent: Control, title: String, value: String, update: Callable, hide := false) -> LineEdit:
	if Phone.active:
		var row := HBoxContainer.new()
		parent.add_child(row)
		parent = row
		var caption := label(row,title,28,Art.DIM)
		caption.custom_minimum_size.x = 186
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	else:
		label(parent,title,18,Art.DIM)
	var field := LineEdit.new()
	field.text = value
	field.secret = hide
	field.custom_minimum_size.y = 86 if Phone.active else 48
	if Phone.active:
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.accessibility_name = title
		field.clear_button_enabled = true
		if hide:
			field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD
			if registering:
				field.placeholder_text = "至少 8 位"
		elif title == "房间码":
			field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
			field.max_length = 6
			field.placeholder_text = "6 位数字"
		field.text_submitted.connect(func(_text):
			field.release_focus()
			if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
				DisplayServer.virtual_keyboard_hide())
	field.text_changed.connect(update)
	parent.add_child(field)
	return field

func column(x: int,y: int,w: int,h: int) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	page.add_child(scroll)
	place(scroll,x,y,w,h)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation",12)
	scroll.add_child(box)
	return box

func render() -> void:
	var room = data.get("room")
	var modern: bool = data.get("lobby_api",0)==1
	if modern and not is_instance_valid(wire):
		wire = Wire.new()
		wire.session = self
		add_child(wire)
	elif not modern and is_instance_valid(wire):
		remove_child(wire)
		wire.queue_free()
		wire = null
	if Phone.active:
		_place_phone_notice(room)
	if room != null and room.has("game") and board != null:
		board.update_room(room)
		end_button.visible = Phone.active or room.get("can_end_match",false)
		if is_instance_valid(hub):
			hub.sync()
		return
	var tea: bool = modern and (room==null or (room.get("managed",false) and not room.get("incompatible",false) and not room.has("game")))
	if tea and is_instance_valid(hub) and not hub.game and hub.room.get("code","")==("" if room==null else room.code):
		hub.sync()
		return
	clear_page()
	landscape.visible = room == null or not room.has("game")
	queue_redraw()
	if room != null and room.has("game"):
		board = Board.new()
		board.room = room
		board.play.connect(func(action): request("move",{"code":room.code,"rev":int(board.room.rev),"action":action}))
		board.leave.connect(func(): request("leave",{"code":room.code}))
		board.rematch.connect(func(): request("rematch",{"code":room.code,"rev":int(board.room.rev)}))
		page.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if modern: _mount_hub(true)
		if Phone.active:
			end_button = button(page,"菜单",_table_menu)
			if is_instance_valid(hub): hub._badges()
			place(end_button,Phone.bounds().end.x-168,9,141,72)
			return
		var confirm := ConfirmationDialog.new()
		confirm.title = "提前结束对局"
		confirm.dialog_text = "扩展房不计账户积分，所有玩家将回到本房间。" if room.has("modset") else "只结算已打完的局，所有玩家将回到本房间。"
		confirm.ok_button_text = "结束对局"
		confirm.cancel_button_text = "继续玩"
		confirm.confirmed.connect(_end_match)
		page.add_child(confirm)
		end_button = button(page,"提前结束对局",func(): confirm.popup_centered())
		end_button.add_theme_font_size_override("font_size",17)
		end_button.custom_minimum_size.y = 35
		place(end_button,37,861,151,35)
		end_button.visible = room.get("can_end_match",false)
		var away := button(page,"暂离牌桌",func(): get_tree().change_scene_to_file("res://menu.tscn"))
		away.tooltip_text = "座位会保留，重新登录即可回来"
		away.add_theme_font_size_override("font_size",17)
		away.custom_minimum_size.y = 35
		place(away,1268,861,120,35)
		return
	if tea:
		landscape.scene = Scenery.HALL if room==null else Scenery.ROOM
		_mount_hub(false)
		return
	# Older servers and pre-update, code-only rooms retain their original controls.
	if is_instance_valid(wire): wire.listen({})
	landscape.scene = Scenery.GATE if data.is_empty() else Scenery.HALL
	if data.is_empty():
		if configuring:
			var server := Address.new()
			page.add_child(server)
			server.setup(self)
			return
		var login := Login.new()
		page.add_child(login)
		login.setup(self)
		return
	var mast := label(page,"竹间麻将·联机对战",32,Ink.PAPER)
	mast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var back := button(page,"返回主菜单",_back if Phone.active else _menu)
	place(mast,75,39,320,60)
	place(back,1198,45,147,48)
	if Phone.active:
		var area := Phone.bounds()
		place(mast,area.position.x+48,24,418,79)
		place(back,area.end.x-248,24,200,79)
		mast.add_theme_font_size_override("font_size",37)
	var left := _phone_column(1) if Phone.active else column(76,155,610,680)
	var right := _phone_column(2) if Phone.active else column(763,155,592,680)
	label(left,"%s   ·   %d 积分" % [data.user.name,data.user.points],29,Art.GOLD)
	if room == null:
		characters_for_room = ""
		hard_bots_for_room = ""
		var create := button(left,"创建房间",func(): request("create"))
		if Phone.active: Ink.primary_button(create)
		if not Cards.signature.is_empty() and data.get("augment_api",0) == Cards.Packs.API:
			button(left,"创建扩展房  ·  不计积分",func(): request("create",{"modded":true}))
		input_row(left,"房间码",room_code,func(v): room_code=v)
		button(left,"加入房间",func(): request("join",{"code":room_code}))
		for c in data.challenges:
			button(left,"%s 邀你加入 %s" % [c.name,c.code],func(): request("join",{"code":c.code}))
		button(left,"退出账号",func(): request("logout"))
	else:
		if Phone.active:
			label(left,"房间 %s　　　%d / 4 人" % [room.code,room.members.size()],34)
		else:
			label(left,"房间  "+room.code,34)
			label(left,"入座 %d / 4" % room.members.size(),19,Art.DIM)
		if room.has("modset"):
			label(left,"扩展房  ·  不计账户积分",21,Ink.GOLD)
		if room.get("incompatible",false):
			label(left,"扩展包版本不符，请恢复原包并重启。",22,Ink.GOLD)
			if room.status != "playing":
				button(left,"离开房间",func(): request("leave",{"code":room.code}))
			elif room.get("can_end_match",false):
				button(left,"提前结束扩展对局",func():
					Phone.dialog(self,"提前结束对局","扩展房不计积分，所有玩家将回到房间。",
						[["结束对局",func(): request("end_match",{"code":room.code,"rev":int(room.rev)})]],"取消"))
			button(left,"退出账号",func(): request("logout"))
			return
		var host: bool = room.get("host_seat",room.members[0].seat)==room.seat
		for p in room.members:
			var detail := "" if p.get("is_bot", false) else "　·　%d 积分" % p.points
			var nickname: String = p.name
			if p.get("is_bot",false) and (host or room.has("bot_level")):
				var level := int(hard_bots_for_room==room.code) if host else int(room.bot_level)
				nickname = Board.Round.bot_name(nickname,level)
			label(left,"%d 号位　%s%s" % [p.seat+1,nickname,detail])
		if host:
			var can_set: bool = data.get("bot_level_api",0)==1 and room.members.any(func(p): return p.get("is_bot",false))
			if room.members.size() < 4 or can_set:
				var bots := HBoxContainer.new()
				bots.add_theme_constant_override("separation",16)
				left.add_child(bots)
				if room.members.size() < 4:
					button(bots,"添加人机",func(): request("add_bot",{"code":room.code,"rev":int(room.rev)})).size_flags_horizontal = Control.SIZE_EXPAND_FILL
				if can_set:
					var save_level := func(value):
						hard_bots_for_room = room.code if value else ""
						render.call_deferred()
						return true
					var level := difficulty_button(bots,int(hard_bots_for_room==room.code),save_level)
					level.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation",16)
			left.add_child(row)
			if data.get("character_api",0)==1:
				character_switch(row,characters_for_room==room.code,func(on): characters_for_room=room.code if on else "")
			var start := button(row,"开始五局对战",func():
				var payload := {"code":room.code,"rev":int(room.rev),"characters":characters_for_room==room.code}
				if can_set:
					payload.bot_level = int(hard_bots_for_room==room.code)
				request("start",payload))
			start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			start.disabled = room.members.size()!=4
			if Phone.active and not start.disabled: Ink.primary_button(start)
		else:
			label(left,"等待房主开局",20,Art.DIM)
		button(left,"离开房间",func(): request("leave",{"code":room.code}))
	label(right,"我的好友",32)
	input_row(right,"好友用户名",friend_name,func(v): friend_name=v)
	button(right,"添加好友",func(): request("friend",{"name":friend_name}))
	for f in data.friends:
		var row := HBoxContainer.new()
		right.add_child(row)
		label(row,"%s　%d 分" % [f.name,f.points],19).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if f.accepted:
			if room != null:
				button(row,"邀请入房",func(): request("challenge",{"name":f.name,"code":room.code}))
		elif f.outgoing:
			label(row,"已申请",18,Art.DIM)
		else:
			button(row,"接受",func(): request("friend",{"name":f.name}))
			button(row,"拒绝",func(): request("decline",{"name":f.name}))

func _phone_column(index: int) -> VBoxContainer:
	var area := phone_panels[index].grow(-28)
	var box := column(int(area.position.x),int(area.position.y),int(area.size.x),int(area.size.y))
	box.add_theme_constant_override("separation",14)
	return box
