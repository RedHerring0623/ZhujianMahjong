extends "res://ui/menu_style.gd"

const Board = preload("res://ui/online_board.gd")
var api := HTTPRequest.new()
var interval := Timer.new()
var page := Control.new()
var notice := Label.new()
var config := ConfigFile.new()
var endpoint := "http://127.0.0.1:8080"
var token := ""
var pending := ""
var account := ""
var secret := ""
var invite := ""
var friend_name := ""
var room_code := ""
var data := {}
var registering := false
var board: Board

func _ready() -> void:
	super()
	config.load("user://online.cfg")
	endpoint = config.get_value("server","url",endpoint)
	add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(notice)
	place(notice,60,854,1300,38)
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
	draw_rect(Rect2(Vector2.ZERO,size), Color("#0e2923"))

func request(route: String, payload := {}) -> void:
	if pending == "state" and route != "state":
		api.cancel_request()
		pending = ""
	if not pending.is_empty():
		return
	endpoint = endpoint.strip_edges().trim_suffix("/")
	if not endpoint.begins_with("http://") and not endpoint.begins_with("https://"):
		notice.text = "服务器地址需以 http:// 或 https:// 开头"
		return
	var headers := PackedStringArray(["Content-Type: application/json"])
	if not token.is_empty():
		headers.append("Authorization: Bearer "+token)
	pending = route
	if route!="state":
		notice.text = "正在连接服务器…"
	var err := api.request(endpoint+"/api/"+route,headers,HTTPClient.METHOD_POST,JSON.stringify(payload))
	if err != OK:
		pending = ""
		notice.text = "无法连接，请检查服务器地址"

func _response(result: int, status: int, _headers: PackedStringArray, bytes: PackedByteArray) -> void:
	var route := pending
	pending = ""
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
			render()
		elif status == 409:
			request("state")
		return
	if reply.has("token"):
		token = reply.token
		config.set_value("server","url",endpoint)
		config.save("user://online.cfg")
		secret = ""
		invite = ""
		request("state")
	elif route == "logout":
		token = ""
		data = {}
		notice.text = ""
		render()
	else:
		if route != "state" or notice.text in ["连接中断，正在尝试重连…","正在连接服务器…"]:
			notice.text = "邀请已发送" if route == "challenge" else ""
		if data != reply:
			data = reply
			render()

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
		return
	clear_page()
	if room != null and room.has("game"):
		board = Board.new()
		board.room = room
		board.play.connect(func(action): request("move",{"code":room.code,"rev":int(board.room.rev),"action":action}))
		board.leave.connect(func(): request("leave",{"code":room.code}))
		page.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var away := button(page,"暂离牌桌",func(): get_tree().change_scene_to_file("res://menu.tscn"))
		away.tooltip_text = "座位会保留，重新登录即可回来"
		place(away,1244,847,150,48)
		return
	var mast := label(page,"竹间麻将   /   联机对战",34)
	place(mast,75,45,720,60)
	place(button(page,"返回主菜单",func(): get_tree().change_scene_to_file("res://menu.tscn")),1180,45,175,50)
	if data.is_empty():
		var box := column(445,160,550,680)
		label(box,"邀请码注册" if registering else "登录牌桌",36)
		input_row(box,"服务器地址",endpoint,func(v): endpoint=v)
		input_row(box,"用户名",account,func(v): account=v)
		input_row(box,"密码",secret,func(v): secret=v,true)
		if registering:
			input_row(box,"一次性邀请码",invite,func(v): invite=v)
		button(box,"注册并登录" if registering else "登录",func():
			request("register" if registering else "login",{"name":account,"password":secret,"invite":invite}))
		button(box,"返回登录" if registering else "使用邀请码注册",func(): registering=not registering; render())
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
			label(left,"%d 号位　%s　·　%d 积分" % [p.seat+1,p.name,p.points])
		if room.members[0].seat == room.seat:
			button(left,"开始三局对战",func(): request("start",{"code":room.code,"rev":int(room.rev)})).disabled = room.members.size()!=4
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
