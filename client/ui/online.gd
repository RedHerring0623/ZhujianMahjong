extends "res://ui/menu_style.gd"

const Board = preload("res://ui/online_board.gd")
const Cards = preload("res://game/augments.gd")
var api := HTTPRequest.new()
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
var landscape := Summit.new()
var phone_panels: Array[Rect2] = []

func _ready() -> void:
	super()
	Cards.load_mods()
	landscape.show_behind_parent = true
	add_child(landscape)
	endpoint = endpoint.strip_edges().trim_suffix("/")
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
	add_child(api)
	api.timeout = 20
	api.request_completed.connect(_response)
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
	if is_instance_valid(board):
		return
	var shift := 0.0
	var keyboard := DisplayServer.virtual_keyboard_get_height()
	var field := get_viewport().gui_get_focus_owner()
	if keyboard > 0 and field is LineEdit:
		var to_pixels := get_viewport().get_screen_transform()*field.get_global_transform_with_canvas()
		var bottom := (to_pixels*Vector2(0,field.size.y+26)).y
		var top := DisplayServer.window_get_size().y-keyboard
		shift = minf(0,page.position.y+(top-bottom)/to_pixels.y.y)
	if absf(shift-page.position.y)>0.5:
		page.position.y = shift
		queue_redraw()

func _menu() -> void:
	get_tree().change_scene_to_file("res://menu.tscn")

func _back() -> void:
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
	if board.room.get("can_end_match",false):
		actions.append(["提前结束对局",_confirm_end])
	Phone.dialog(self,"牌桌菜单","暂离会保留座位，重新登录就可以回来。",actions,"继续对局")

func _confirm_end() -> void:
	var message := "扩展房不计账户积分，所有玩家将回到本房间。" if board.room.has("modset") else "只结算已打完的局，所有玩家将回到本房间。"
	Phone.dialog(self,"提前结束对局",message,
		[["结束对局",_end_match]],"继续对局")

func _end_match() -> void:
	request("end_match",{"code":board.room.code,"rev":int(board.room.rev)})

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
	if Phone.active:
		if is_instance_valid(board):
			draw_rect(Phone.screen,Ink.SHADE)
			return
		if not data.is_empty():
			draw_rect(Phone.screen,Color("#032126c7"))
		draw_set_transform(page.position)
		if data.is_empty():
			Ink.panel(self,phone_panels[0])
			Ink.rule(self,Vector2(phone_panels[0].get_center().x,204),322,Ink.LINE)
		else:
			Ink.panel(self,phone_panels[1])
			Ink.panel(self,phone_panels[2])
		return
	if is_instance_valid(board):
		draw_rect(Rect2(Vector2.ZERO,size),Ink.SHADE)
	elif data.is_empty():
		Ink.panel(self,Rect2(66,95,582,710))
		Ink.rule(self,Vector2(357,191),241,Ink.LINE)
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
		pending = ""
	if not pending.is_empty():
		return
	var headers := PackedStringArray(["Content-Type: application/json"])
	if not token.is_empty():
		headers.append("Authorization: Bearer "+token)
		if not Cards.signature.is_empty():
			payload = payload.duplicate()
			payload.modset = Cards.signature
	pending = route
	if route in ["login","register"]:
		notice.text = "正在连接服务器…"
	var err := api.request(endpoint+"/api/"+route,headers,HTTPClient.METHOD_POST,JSON.stringify(payload))
	if err != OK:
		pending = ""
		notice.text = "无法连接，请检查服务器地址"
	elif route in ["login","register"]:
		submitted_login = {"name":payload.name.strip_edges(), "password":payload.password}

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
		if data != reply:
			var previous = data.get("room")
			data = reply
			render()
			if previous is Dictionary and previous.get("status") == "playing" and room_returned_to_waiting(previous.code):
				notice.text = "扩展房已提前结束，不计账户积分。" if previous.has("modset") else "房主已提前结束对局，已完成的局已结算。"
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
	if Phone.active:
		_place_phone_notice(room)
	if room != null and room.has("game") and board != null:
		board.update_room(room)
		end_button.visible = Phone.active or room.get("can_end_match",false)
		return
	clear_page()
	landscape.visible = room == null or not room.has("game")
	queue_redraw()
	if room != null and room.has("game"):
		board = Board.new()
		board.room = room
		board.play.connect(func(action): request("move",{"code":room.code,"rev":int(board.room.rev),"action":action}))
		board.leave.connect(func(): request("leave",{"code":room.code}))
		page.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if Phone.active:
			end_button = button(page,"菜单",_table_menu)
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
	var mast := label(page,"竹间麻将·联机对战",32,Ink.PAPER)
	mast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var back := button(page,"返回主菜单",_back if Phone.active else _menu)
	place(mast,110 if data.is_empty() else 75,118 if data.is_empty() else 39,320,60)
	place(back,460 if data.is_empty() else 1198,124 if data.is_empty() else 45,147,48)
	if Phone.active:
		var area := phone_panels[0] if data.is_empty() else Phone.bounds()
		var y := 102 if data.is_empty() else 24
		place(mast,area.position.x+48,y,418,79)
		place(back,area.end.x-248,y,200,79)
		if registering:
			back.text = "返回登录"
		mast.add_theme_font_size_override("font_size",37)
	if data.is_empty():
		var box := column(int(phone_panels[0].position.x)+48,222 if registering else 252,650,563) if Phone.active else column(115,219 if registering else 250,484,546)
		box.add_theme_constant_override("separation",22 if Phone.active else 16)
		label(box,"邀请码注册" if registering else "登录牌桌",36,Ink.GOLD)
		input_row(box,"用户名",account,func(v): account=v)
		input_row(box,"密码",secret,func(v): secret=v,true)
		if registering:
			input_row(box,"一次性邀请码",invite,func(v): invite=v)
		if not Phone.active and ClassDB.class_exists(LOGIN_STORE):
			var remember := CheckBox.new()
			remember.text = "在这台电脑上记住用户名和密码"
			remember.add_theme_font_size_override("font_size",18)
			for state in ["normal","hover","pressed","hover_pressed"]:
				remember.add_theme_stylebox_override(state,StyleBoxEmpty.new())
			remember.add_theme_icon_override("unchecked",preload("res://assets/ink/unchecked.svg"))
			remember.add_theme_icon_override("checked",preload("res://assets/ink/checked.svg"))
			remember.button_pressed = remember_login
			remember.toggled.connect(_toggle_remember.bind(remember))
			box.add_child(remember)
		var enter := button(box,"注册并登录" if registering else "登录",func():
			request("register" if registering else "login",{"name":account,"password":secret,"invite":invite}))
		Ink.primary_button(enter)
		if not (Phone.active and registering):
			button(box,"返回登录" if registering else "使用邀请码注册",_toggle_registration)
		return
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
		for p in room.members:
			var detail := "" if p.get("is_bot", false) else "　·　%d 积分" % p.points
			label(left,"%d 号位　%s%s" % [p.seat+1,p.name,detail])
		if room.get("host_seat", room.members[0].seat) == room.seat:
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
						return true
					var level := difficulty_button(bots,int(hard_bots_for_room==room.code),save_level,true)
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
