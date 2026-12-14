extends "res://ui/menu_style.gd"

const Board = preload("res://ui/online_board.gd")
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
var data := {}
var registering := false
var board: Board
var end_button: Button
var landscape := Summit.new()

func _ready() -> void:
	super()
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
	render()

func _draw() -> void:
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
	var saved: Dictionary = ClassDB.class_call_static(LOGIN_STORE,"read_login",endpoint) if ClassDB.class_exists(LOGIN_STORE) else {}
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
				notice.text = "房主已提前结束对局，已完成的局已结算。"
		if route == "state" and is_instance_valid(board):
			board.retry_unconfirmed_pick()

func room_returned_to_waiting(code: String) -> bool:
	var room = data.get("room")
	return room is Dictionary and room.code == code and room.status == "waiting"

func clear_page() -> void:
	for n in page.get_children():
		page.remove_child(n)
		n.queue_free()
	board = null

func input_row(parent: Control, title: String, value: String, update: Callable, hide := false) -> LineEdit:
	label(parent,title,18,Art.DIM)
	var field := LineEdit.new()
	field.text = value
	field.secret = hide
	field.custom_minimum_size.y = 48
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
	if room != null and room.has("game") and board != null:
		board.update_room(room)
		end_button.visible = room.get("can_end_match",false)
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
		var confirm := ConfirmationDialog.new()
		confirm.title = "提前结束对局"
		confirm.dialog_text = "只结算已打完的局，所有玩家将回到本房间。"
		confirm.ok_button_text = "结束对局"
		confirm.cancel_button_text = "继续玩"
		confirm.confirmed.connect(func(): request("end_match",{"code":board.room.code,"rev":int(board.room.rev)}))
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
	var back := button(page,"返回主菜单",func(): get_tree().change_scene_to_file("res://menu.tscn"))
	place(mast,110 if data.is_empty() else 75,118 if data.is_empty() else 39,320,60)
	place(back,460 if data.is_empty() else 1198,124 if data.is_empty() else 45,147,48)
	if data.is_empty():
		var box := column(115,219 if registering else 250,484,546)
		box.add_theme_constant_override("separation",16)
		label(box,"邀请码注册" if registering else "登录牌桌",36,Ink.GOLD)
		input_row(box,"用户名",account,func(v): account=v)
		input_row(box,"密码",secret,func(v): secret=v,true)
		if registering:
			input_row(box,"一次性邀请码",invite,func(v): invite=v)
		if ClassDB.class_exists(LOGIN_STORE):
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
		button(box,"返回登录" if registering else "使用邀请码注册",func():
			if not pending.is_empty(): return
			registering = not registering
			if registering:
				account = ""
				secret = ""
			else:
				_restore_login()
			render())
		return
	var left := column(76,155,610,680)
	var right := column(763,155,592,680)
	label(left,"%s   ·   %d 积分" % [data.user.name,data.user.points],29,Art.GOLD)
	if room == null:
		button(left,"创建房间",func(): request("create"))
		input_row(left,"房间码",room_code,func(v): room_code=v)
		button(left,"加入房间",func(): request("join",{"code":room_code}))
		for c in data.challenges:
			button(left,"%s 邀你加入 %s" % [c.name,c.code],func(): request("join",{"code":c.code}))
		button(left,"退出账号",func(): request("logout"))
	else:
		label(left,"房间  "+room.code,34)
		label(left,"入座 %d / 4" % room.members.size(),19,Art.DIM)
		for p in room.members:
			var detail := "" if p.get("is_bot", false) else "　·　%d 积分" % p.points
			label(left,"%d 号位　%s%s" % [p.seat+1,p.name,detail])
		if room.get("host_seat", room.members[0].seat) == room.seat:
			if room.members.size() < 4:
				button(left,"添加人机",func(): request("add_bot",{"code":room.code,"rev":int(room.rev)}))
			button(left,"开始五局对战",func(): request("start",{"code":room.code,"rev":int(room.rev)})).disabled = room.members.size()!=4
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
