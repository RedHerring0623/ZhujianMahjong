extends "res://ui/teahouse/widgets.gd"

const Rooms = preload("res://ui/teahouse/rooms.gd")
const Waiting = preload("res://ui/teahouse/waiting.gd")
const Watching = preload("res://ui/teahouse/watching.gd")
const People = preload("res://ui/teahouse/people.gd")
const Chat = preload("res://ui/teahouse/chat.gd")
const Form = preload("res://ui/teahouse/form.gd")
const Member = preload("res://ui/teahouse/member.gd")
const Wire = preload("res://ui/teahouse/wire.gd")

var session
var wire: Wire
var room := {}
var game := false
var lobby: Rooms
var waiting: Waiting
var spectator: Watching
var people: People
var chat: Chat
var expanded: Chat
var heading_row: Control
var status_line: Label
var user_button: Button
var user_picture: TextureRect
var messages_button: Button
var chat_button: Button
var layer: ColorRect
var pane: Control
var dialog := ""
var drawer: People
var form: Form
var toast: Label
var invite_target := ""
var last_heading := []
var known := {}
var invitations := {}
var join_info := {}
var last_invite := {}
var countdown: Label
var modal_data := {}
var auto_close_for_turn := false

func setup(client, network: Wire, on_board := false) -> void:
	session = client
	wire = network
	game = on_board
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	room = session.data.room if session.data.get("room")!=null else {}
	wire.presence_changed.connect(_status)
	wire.inbox_changed.connect(_badges)
	wire.hint.connect(hint)
	wire.detail.connect(_result)
	if not wire.watching.is_empty(): wire.observe("")
	if game:
		wire.listen({})
		if not mobile:
			chat_button = btn(self,"",Rect2(197,860,58,36),open_chat.bind({}),"normal","chat",16)
			chat_button.tooltip_text = "聊天"
	elif room.is_empty():
		wire.refresh_rooms()
		_header()
		lobby = Rooms.new()
		var rect := Rect2(39,155,944,448)
		if mobile:
			rect = Rect2(39-Phone.extra,158,1362+Phone.extra*2,673)
		position_at(self,lobby,rect)
		lobby.setup(self)
		if not mobile:
			people = People.new()
			position_at(self,people,Rect2(1003,155,398,704))
			people.setup(self)
			chat = Chat.new()
			position_at(self,chat,Rect2(39,622,944,237))
			wire.listen({"channel":"world"})
			chat.setup(self)
		else: wire.listen({})
	else:
		_header()
		waiting = Waiting.new()
		position_at(self,waiting,Rect2(Vector2.ZERO,Phone.BASE))
		waiting.mouse_filter = MOUSE_FILTER_IGNORE
		waiting.setup(self)
		if not mobile or Phone.extra>=110:
			chat = Chat.new()
			var chat_x := 997+Phone.extra*0.39
			position_at(self,chat,Rect2(chat_x,151,Phone.bounds().end.x-chat_x-39,568))
			wire.listen({"channel":"room","code":room.code})
			chat.setup(self)
		else: wire.listen({})
	sync()

func _header() -> void:
	if is_instance_valid(heading_row):
		remove_child(heading_row)
		heading_row.queue_free()
	var x := 39.0-Phone.extra
	var w := 1362.0+Phone.extra*2
	heading_row = box(self,Rect2(x,20,w,94),Color("#08272bed"))
	var left := heading_row
	var user: Dictionary = session.data.user
	var h := 74 if mobile else 54
	var y := (94-h)*0.5
	if room.is_empty():
		txt(left,"竹间茶楼",Rect2(27,3,228,86),49,GOLD,LEFT,true)
		status_line = txt(left,"",Rect2(255,12,285,70),22 if mobile else 19,JADE)
		var ux := 523 if mobile else 566
		user_button = btn(left,"",Rect2(ux,9,258,76),profile.bind(user.name),"flat")
		user_button.tooltip_text = "个人资料 · "+user.name
		user_picture = picture(user_button,Scenery.portrait(int(user.avatar)),Rect2(6,6,64,64))
		txt(user_button,user.name,Rect2(79,2,169,38),25 if mobile else 21)
		txt(user_button,"%d 积分" % user.points,Rect2(79,38,169,33),21 if mobile else 18,GOLD)
		if mobile:
			messages_button = btn(left,"好友",Rect2(w-570,y,169,h),people_window.bind(0,false),"normal","friends",23)
			chat_button = btn(left,"聊天",Rect2(w-390,y,172,h),open_chat.bind({}),"normal","chat",23)
			btn(left,"更多",Rect2(w-205,y,182,h),more,"normal","gear")
		else:
			btn(left,"战绩",Rect2(w-502,y,98,h),history,"flat","history")
			btn(left,"排行",Rect2(w-397,y,98,h),ranking,"flat","rank")
			btn(left,"退出账号",Rect2(w-288,y,123,h),request.bind("logout"),"flat","",18)
			btn(left,"返回主菜单",Rect2(w-158,y,138,h),session._menu,"normal","back",18)
	else:
		var badge := "私人" if room.private else "公开"
		if room.locked: badge += " · 密码"
		txt(left,room.title,Rect2(29,5,333,81),39,GOLD,LEFT,true)
		btn(left,"# "+room.code,Rect2(369,y,193,h),copy_code,"flat","copy",26 if mobile else 22).tooltip_text = "复制房间号"
		var feature := Rooms.features(room)
		txt(left,badge,Rect2(564,5 if feature else 12,200,42 if feature else 69),22 if mobile else 19,PAPER)
		if feature: txt(left,feature,Rect2(553,45,230,40),21 if mobile else 18,GOLD)
		messages_button = btn(left,"好友",Rect2(w-575,y,169,h),people_window.bind(0,false),"normal","friends",24 if mobile else 20)
		chat_button = btn(left,"聊天",Rect2(w-393,y,171,h),open_chat.bind({}),"normal","chat",24 if mobile else 20)
		btn(left,"暂离房间",Rect2(w-210,y,188,h),away,"normal","back")
	last_heading = [user,room.get("title",""),room.get("private"),room.get("locked"),Rooms.features(room)]
	_status()
	_badges()

func _status() -> void:
	if is_instance_valid(status_line):
		status_line.text = "连接中…" if wire.ping<0 else "%d 人在线   ·   %d ms" % [wire.online,wire.ping]

func _badges() -> void:
	if not is_inside_tree() or session.data.is_empty(): return
	var count: int = session.data.challenges.size()
	for f in session.data.friends:
		if not f.accepted and not f.outgoing:
			count += 1
	count += int(wire.inbox.private)
	if is_instance_valid(messages_button):
		messages_button.text = "好友"+(" %d" % mini(99,count) if count else "")
	var chats := int(wire.inbox.room)+int(wire.inbox.private)
	if wire.world_alerts and not game: chats += int(wire.inbox.world)
	var badge := " "+str(mini(chats,99)) if chats>0 else ""
	if game and mobile and is_instance_valid(session.end_button):
		session.end_button.text = "菜单"+badge
	elif is_instance_valid(chat_button):
		if game:
			chat_button.icon_alignment = LEFT if chats>0 else MIDDLE
			chat_button.alignment = RIGHT
			chat_button.text = ("9+" if chats>9 else str(chats)) if chats else ""
		else:
			chat_button.text = "聊天"+badge
		button_style(chat_button,"selected" if chats else "normal")

func sync() -> void:
	var data: Dictionary = session.data
	var previous := room
	room = data.room if data.get("room")!=null else {}
	if not game and last_heading!=[data.user,room.get("title",""),room.get("private"),room.get("locked"),Rooms.features(room)]:
		_header()
	if is_instance_valid(waiting): waiting.sync()
	if is_instance_valid(people): people.sync()
	if is_instance_valid(drawer): drawer.sync()
	if wire.channel.get("channel")=="private" and not friend(wire.channel.name):
		wire.listen(default_channel())
	for f in data.friends:
		if not f.accepted: continue
		if not game and wire.friend_alerts and known.get(f.name,"")=="offline" and f.presence!="offline":
			hint(f.name+" 上线了")
		known[f.name] = f.presence
	if not previous.is_empty() and previous.code==room.get("code"):
		for p in room.members:
			for old in previous.members:
				if old.name!=p.name: continue
				if p.get("delegated",false) and not old.get("delegated",false):
					hint(p.name+" 离线满 90 秒，已由人机代打")
				elif old.online!=p.online:
					hint(p.name+(" 已重新连接" if p.online else " 暂时离线"))
	if room.is_empty():
		for letter in data.challenges:
			if not invitations.has(letter.invitation) and dialog.is_empty():
				invitations[letter.invitation] = true
				show_letter(letter,false)
				break
	_badges()

func friend(nickname: String) -> bool:
	return session.data.friends.any(func(f): return f.accepted and f.name==nickname)

func default_channel() -> Dictionary:
	return {"channel":"world"} if room.is_empty() else {"channel":"room","code":room.code}

func request(route: String, body := {}) -> void:
	session.request(route,body)

func act(route: String, extra := {}) -> void:
	if room.is_empty(): return
	var body := {"code":room.code,"rev":int(room.rev)}
	body.merge(extra)
	request(route,body)

func on_success(route: String) -> void:
	match route:
		"settings","transfer","kick","remove_bot","add_bot","preferences","unfriend","block","unblock","decline","friend","dismiss":
			close()
			if route=="block" or route=="unblock": wire.listen(wire.channel,true)
			if route=="friend": hint("好友列表已更新")
			if route=="settings": hint("房间设置已保存")
		"challenge":
			wire.sent_invites[invite_target] = wire.now()+15
			hint("邀请已发出，60 秒内有效")
			if is_instance_valid(drawer):
				drawer.cached = []
				drawer.sync()
		"rematch": hint("已确认再来，等待同桌选择")

func on_error(route: String, status: int, reason: String) -> void:
	if status==428 and route=="join" and not join_info.is_empty():
		_password()
	elif status==404 and route=="quick":
		confirm("暂无合适的牌局","当前没有可快速加入的房间，要自己开一桌吗？","创建房间",create)
	elif is_instance_valid(form) and route in ["settings","create"]:
		form.error.text = reason
		form.error.add_theme_color_override("font_color",CORAL)
	else:
		if status in [409,410] and dialog in ["seat","invite","confirmation"]: close()
		hint(reason)
	if route in ["quick","join"]: wire.refresh_rooms()

func hint(message: String) -> void:
	if not is_inside_tree(): return
	if is_instance_valid(toast):
		toast.hide()
		toast.queue_free()
	toast = txt(self,message,Rect2(264,33,912,62),27 if mobile else 22,PAPER,MIDDLE)
	var background := Ink.skin("normal")
	background.bg_color = Color("#092328f7")
	background.border_color = GOLD
	toast.add_theme_stylebox_override("normal",background)
	toast.z_index = 30
	var t := toast.create_tween()
	t.tween_interval(3.3)
	t.tween_property(toast,"modulate:a",0.0,0.35)
	t.tween_callback(toast.queue_free)

func popup(key: String, title: String, dimensions: Vector2, sheet := true) -> Control:
	close()
	dialog = key
	layer = ColorRect.new()
	layer.name = "Modal"
	layer.color = Color("#031619bf")
	var screen := Phone.screen if mobile else Rect2(Vector2.ZERO,Phone.BASE)
	position_at(self,layer,screen)
	var rect := Rect2(Phone.BASE*0.5-dimensions*0.5-screen.position,dimensions)
	pane = box(layer,rect,Color("#09282bfe")) if sheet else Control.new()
	if not sheet: position_at(layer,pane,rect)
	pane.mouse_filter = MOUSE_FILTER_STOP
	if not title.is_empty():
		txt(pane,title,Rect2(43,17,dimensions.x-184,73),39,GOLD,LEFT,true)
		btn(pane,"",Rect2(dimensions.x-100,16,76,hit),close,"flat","close").accessibility_name = "关闭"
		pane.draw.connect(func(): Ink.rule(pane,Vector2(dimensions.x*0.5,100),dimensions.x*0.5-39,LINE))
	if game and is_instance_valid(session.board):
		auto_close_for_turn = session.board.g.stage!="play" or not session.board.has_action()
	if key not in ["invite","chat"]: animate_open(pane)
	return pane

func close() -> void:
	if not is_instance_valid(layer): return
	if is_instance_valid(spectator):
		wire.observe("")
		spectator = null
	var reset := is_instance_valid(expanded)
	var focus := get_viewport().gui_get_focus_owner()
	if focus and layer.is_ancestor_of(focus): focus.release_focus()
	remove_child(layer)
	layer.queue_free()
	layer = null
	form = null
	drawer = null
	pane = null
	expanded = null
	countdown = null
	dialog = ""
	modal_data = {}
	if reset:
		if is_instance_valid(chat):
			chat.show()
			chat.sync()
		else:
			wire.listen({})
	elif is_instance_valid(chat):
		chat.acknowledge()

func back() -> bool:
	if not is_instance_valid(layer): return false
	close()
	return true

func confirm(title: String, description: String, yes: String, action: Callable, danger := false) -> void:
	var p := popup("confirmation",title,Vector2(747,362))
	var note := txt(p,description,Rect2(43,124,661,98),26,PAPER,MIDDLE)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	btn(p,"取消",Rect2(47,248,300,78),close)
	btn(p,yes,Rect2(379,248,319,78),action,"danger" if danger else "gold")

func copy_code() -> void:
	DisplayServer.clipboard_set(room.code)
	hint("已复制房间号 "+room.code)

func leave_room() -> void:
	confirm("离开房间","离开后将让出座位，房主离开时由最早入座的牌友接任。","离开房间",act.bind("leave"),true)

func away() -> void:
	confirm("暂离房间","暂离将保留座位，下次登录即可回来。","返回主菜单",session._menu)

func confirm_disband() -> void:
	confirm("解散房间","房间内所有玩家将回到茶楼大厅。","确认解散",act.bind("disband"),true)

func create() -> void:
	_settings({})

func edit() -> void:
	_settings(room)

func _settings(current: Dictionary) -> void:
	var p := popup("settings","",Vector2(823,880),false)
	var silk := preload("res://assets/teahouse/scroll.webp")
	picture(p,silk,Rect2(Vector2.ZERO,p.size)).stretch_mode = TextureRect.STRETCH_SCALE
	txt(p,"创建房间" if current.is_empty() else "房间设置",Rect2(79,56,553,78),44,GOLD,LEFT,true)
	btn(p,"",Rect2(668,67,80,72),close,"normal","close").accessibility_name = "关闭设置"
	form = Form.new()
	position_at(p,form,Rect2(24,36,p.size.x-48,787))
	form.mouse_filter = MOUSE_FILTER_IGNORE
	form.setup(self,current)

func room_details(r: Dictionary) -> void:
	var extra := Rooms.features(r)
	var h := 580 if extra else 520
	var p := popup("details",r.title,Vector2(760,h))
	picture(p,Scenery.portrait(int(r.avatar)),Rect2(48,136,121,121))
	txt(p,"房主　"+r.host,Rect2(191,133,510,57),29)
	txt(p,"# "+r.code+"　·　"+Rooms.status(r),Rect2(191,193,510,49),25,JADE)
	var options := "扩展房 · 不计分" if r.modded else "普通房 · 计分"
	options += "　　"+("开启角色" if r.characters else "关闭角色")+"　　"+("困难人机" if r.bot_level else "一般人机")
	txt(p,options,Rect2(36,262,688,58),24,PAPER,MIDDLE)
	var seats := "%d 名真人　·　%d 名人机　·　%d 个空位" % [r.taken-r.bots,r.bots,4-r.taken]
	txt(p,seats,Rect2(46,322,668,50),25,FAINT,MIDDLE)
	if extra:
		var info := "仅观战公开牌面" if r.get("allow_watch",false) else ""
		if r.get("auto_play",false): info += "　离线满 90 秒人机代打，重连后接手"
		txt(p,info.strip_edges(),Rect2(45,374,670,52),24,GOLD,MIDDLE)
	var area := Rect2(171,h-124,418,81)
	if Rooms.watchable(r):
		btn(p,"进入观战",area,watch.bind(r),"gold","tiles",28)
	else:
		var b := btn(p,"输入密码加入" if r.locked else "加入房间",area,join.bind(r.code,bool(r.locked)),"gold","lock" if r.locked else "play",28)
		b.disabled = not Rooms.available(r)

func watch(r: Dictionary) -> void:
	if not room.is_empty() or not Rooms.watchable(r): return
	var p := popup("watch","",Vector2(1362+Phone.extra*2,838),false)
	spectator = Watching.new()
	position_at(p,spectator,Rect2(Vector2.ZERO,p.size))
	spectator.setup(self,r)

func join_code() -> void:
	var p := popup("code","房间码加入",Vector2(667,370))
	var entry := field(p,"请输入 6 位数字",Rect2(48,132,572,78),6)
	entry.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	var submit := func():
		if entry.text.length()!=6 or not entry.text.is_valid_int():
			hint("请填写六位房间号")
			return
		join(entry.text)
	entry.text_submitted.connect(func(_s): submit.call())
	btn(p,"加入房间",Rect2(132,246,403,78),submit,"gold","play",27)
	if not mobile: entry.grab_focus()

func join(code: String, locked := false, token := "") -> void:
	if not room.is_empty():
		hint("请先离开当前房间")
		return
	join_info = {"code":code}
	if not token.is_empty(): join_info.invitation = token
	if locked: _password()
	else: request("join",join_info)

func _password() -> void:
	var p := popup("password","加入房间  # "+join_info.code,Vector2(687,372))
	var entry := field(p,"请输入房间密码",Rect2(48,134,591,78),12,true)
	var submit := func():
		var payload := join_info.duplicate()
		payload.room_password = entry.text
		request("join",payload)
	entry.text_submitted.connect(func(_v): submit.call())
	btn(p,"确认加入",Rect2(138,247,411,78),submit,"gold","lock",27)
	if not mobile: entry.grab_focus()

func empty_seat(host: bool) -> void:
	if not host:
		invite()
		return
	var p := popup("seat","空座位",Vector2(646,262))
	btn(p,"邀请好友",Rect2(44,137,266,79),invite,"gold","friends")
	btn(p,"添加人机",Rect2(332,137,266,79),act.bind("add_bot"),"normal","bots")

func seat_actions(player: Dictionary) -> void:
	var host: bool = room.seat==room.host_seat
	if not host or player.seat==room.seat:
		if not player.is_bot: profile(player.name)
		else: hint("这是一位人机牌友")
		return
	var seat := int(player.seat)
	var next := func(action: String):
		# A newly occupied seat must never receive a stale removal or transfer.
		if not room.members.any(func(p): return p.seat==seat and p.uid==player.uid):
			close()
			hint("座位已变更，请重新选择")
		else:
			act(action,{"seat":seat})
	if player.is_bot:
		confirm("移除人机","移除后可以邀请一位好友入座。","移除人机",next.bind("remove_bot"),true)
		return
	var p := popup("seat",player.name,Vector2(824,265))
	btn(p,"查看资料",Rect2(42,136,230,82),profile.bind(player.name))
	btn(p,"转让房主",Rect2(296,136,230,82),confirm.bind("转让房主","将房主权限交给 "+player.name+"？","确认转让",next.bind("transfer")),"selected","crown")
	btn(p,"移出房间",Rect2(548,136,230,82),confirm.bind("移出房间","该玩家在一分钟内无法重新加入。","确认移出",next.bind("kick"),true),"danger")

func invite() -> void:
	people_window(0,true)

func challenge(nickname: String) -> void:
	invite_target = nickname
	request("challenge",{"code":room.code,"name":nickname})

func people_window(tab: int, inviting := false) -> void:
	var p := popup("people","邀请好友" if inviting else "我的牌友",Vector2(760,816))
	drawer = People.new()
	position_at(p,drawer,Rect2(29,119,702,666))
	drawer.setup(self,tab,inviting)

func friend_request(f: Dictionary) -> void:
	var p := popup("friend","好友申请",Vector2(700,361))
	txt(p,f.name+" 希望和你成为好友",Rect2(40,127,620,79),26,PAPER,MIDDLE)
	btn(p,"婉拒",Rect2(48,235,278,79),request.bind("decline",{"name":f.name}))
	btn(p,"接受",Rect2(370,235,278,79),request.bind("friend",{"name":f.name}),"gold","ready")

func add_friend() -> void:
	var p := popup("friend","添加好友",Vector2(680,366))
	var name_field := field(p,"输入完整的好友用户名",Rect2(47,135,586,76),20)
	var submit := func(): request("friend",{"name":name_field.text.strip_edges()})
	name_field.text_submitted.connect(func(_v): submit.call())
	btn(p,"发送申请",Rect2(151,243,378,78),submit,"gold","add")
	if not mobile: name_field.grab_focus()

func letter(value: Dictionary) -> void:
	show_letter(value,true)

func show_letter(value: Dictionary, full: bool) -> void:
	last_invite = value
	var p := popup("invite","",Vector2(644,454),false)
	var paper := preload("res://assets/teahouse/letter.webp")
	picture(p,paper,Rect2(Vector2.ZERO,p.size)).stretch_mode = TextureRect.STRETCH_SCALE
	txt(p,"竹间邀帖",Rect2(52,22,334,87),50,Ink.INK,LEFT,true)
	var fold := btn(p,"",Rect2(541,20,73,72),close,"normal","close")
	fold.accessibility_name = "收起邀请"

	if not full:
		layer.color = Color.TRANSPARENT
		layer.mouse_filter = MOUSE_FILTER_IGNORE
		p.position = Vector2(Phone.bounds().end.x-680,132)-layer.position
	var seal := Color("#963927")
	picture(p,Scenery.portrait(int(value.avatar)),Rect2(53,131,103,103))
	txt(p,value.name+" 邀你入座",Rect2(178,135,420,53),28,Ink.INK)
	txt(p,value.title+"　%d / 4" % value.taken,Rect2(178,192,418,47),25,seal)
	var detail := ("扩展 · 不计分" if value.modded else "五局海克斯")+("　需密码" if value.locked else "")
	if value.get("allow_watch",false): detail += "　观战"
	if value.get("auto_play",false): detail += "　90秒托管"
	txt(p,detail,Rect2(57,251,383,52),22 if detail.length()>14 else 25,Ink.INK)
	countdown = txt(p,"",Rect2(444,251,129,52),24,seal,RIGHT)
	btn(p,"婉拒",Rect2(65,324,209,77),request.bind("dismiss",{"code":value.code,"invitation":value.invitation}))
	btn(p,"接受邀请",Rect2(297,324,286,77),join.bind(value.code,bool(value.locked),value.invitation),"selected","letter",26)
	animate_open(p)
	Ink.cue(self,Ink.CHOICE_CUE,-13)

func _process(_delta: float) -> void:
	if is_instance_valid(drawer) and drawer.inviting:
		for name_key in wire.sent_invites.keys():
			if wire.sent_invites[name_key]<=wire.now():
				wire.sent_invites.erase(name_key)
				drawer.cached = []
				drawer.sync()
	if is_instance_valid(countdown):
		var seconds := int(last_invite.expires)-wire.now()
		countdown.text = str(maxi(seconds,0))+" 秒"
		if seconds<=0 or not session.data.challenges.any(func(v): return v.invitation==last_invite.invitation):
			close()
	if game and is_instance_valid(layer) and is_instance_valid(session.board):
		var board = session.board
		var must_act: bool = board.g.stage=="play" and board.has_action()
		if must_act and auto_close_for_turn: close()
		auto_close_for_turn = not must_act

func open_chat(channel: Dictionary) -> void:
	var next := channel if not channel.is_empty() else wire.channel
	if next.is_empty(): next = default_channel()
	var dimensions := Vector2(975,783) if not game else Vector2(758 if mobile else 651,523)
	var p := popup("chat","",dimensions,false)
	if game:
		layer.color = Color.TRANSPARENT
		layer.mouse_filter = MOUSE_FILTER_IGNORE
		p.position = Vector2(Phone.bounds().position.x+35,94)-layer.position
	if is_instance_valid(chat): chat.hide()
	wire.listen(next)
	expanded = Chat.new()
	position_at(p,expanded,Rect2(Vector2.ZERO,dimensions))
	expanded.setup(self,true)

func choose_private() -> void:
	people_window(1 if wire.inbox.private>0 else 0,false)

func private_chat(nickname: String) -> void:
	if game and room.status=="playing" and not room.has("modset") and room.members.any(func(p): return p.name==nickname):
		hint("计分对局中请使用房间频道")
		return
	open_chat({"channel":"private","name":nickname})

func message_actions(m: Dictionary) -> void:
	var channel := wire.channel
	var p := popup("message",m.name,Vector2(706,287))
	btn(p,"个人资料",Rect2(43,147,192,78),profile.bind(m.name),"normal","person")
	if m.name!=session.data.user.name:
		btn(p,"屏蔽",Rect2(254,147,187,78),hide_player.bind(m.name),"normal","ban")
		var report := func():
			wire.report(channel,int(m.id))
			close()
		btn(p,"举报消息",Rect2(461,147,200,78),confirm.bind("举报这条消息","这条消息的内容将交给本服管理员审核。","确认举报",report,true),"danger","flag")

func emotes() -> void:
	if wire.channel.is_empty(): return
	var origin := wire.channel
	var popup_chat := is_instance_valid(expanded)
	var p := popup("emotes","表情",Vector2(831,756))
	var say := func(extra: Dictionary):
		close()
		if popup_chat:
			open_chat(origin)
		else: wire.listen(origin)
		if not extra.is_empty(): wire.send(extra)
	var packs := []
	var grid := Control.new()
	position_at(p,grid,Rect2(39,139,463,511))
	var choose := func(pack: int):
		wire.sticker_pack = pack
		for i in packs.size():
			button_style(packs[i],"selected" if i==pack else "flat")
		wipe(grid)
		for j in 16:
			var id := j+pack*16
			var b := btn(grid,"",Rect2((j%4)*116,floori(j/4.0)*130,106,115),say.bind({"sticker":id}),"flat")
			b.tooltip_text = Chat.MOODS[id]
			b.accessibility_name = Chat.MOODS[id]
			picture(b,Chat.sticker(id),Rect2(1,4,103,103))
	for i in 2:
		packs.append(btn(p,["茶楼小鹤","四方牌友"][i],Rect2(211+215*i,17,205,72),choose.bind(i),"flat","",25))
	choose.call(wire.sticker_pack)
	for i in Chat.SHORTCUTS.size():
		var phrase: String = Chat.SHORTCUTS[i]
		btn(p,phrase,Rect2(523,122+i*77,268,70),say.bind({"text":phrase}),"normal","",25)
	btn(p,"返回聊天",Rect2(50,674,434,61 if not mobile else 70),say.bind({}),"selected","chat")

func more() -> void:
	var p := popup("more","我的茶楼",Vector2(690,443))
	btn(p,"我的资料",Rect2(44,133,285,76),profile.bind(session.data.user.name),"normal","person")
	btn(p,"联机战绩",Rect2(359,133,285,76),history,"normal","history")
	btn(p,"积分排行",Rect2(44,229,285,76),ranking,"normal","rank")
	btn(p,"退出账号",Rect2(359,229,285,76),request.bind("logout"),"normal","exit")
	btn(p,"返回主菜单",Rect2(44,325,600,76),session._menu,"normal","back")

func hide_player(nickname: String) -> void:
	confirm("屏蔽玩家","屏蔽后将解除好友关系，互相隐藏聊天消息，也无法互相邀请。","确认屏蔽",request.bind("block",{"name":nickname}),true)

func profile(nickname: String) -> void:
	_loading("profile","个人资料")
	modal_data = {"name":nickname}
	wire.inspect("profile",modal_data)

func history() -> void:
	_loading("history","我的联机战绩")
	wire.inspect("history")

func ranking() -> void:
	_loading("ranking","全服积分榜")
	wire.inspect("ranking")

func _loading(key: String, title: String) -> void:
	var p := popup(key,title,Vector2(850,795))
	txt(p,"正在查询…",Rect2(0,270,p.size.x,76),28,FAINT,MIDDLE)

func _result(route: String, data: Dictionary) -> void:
	if not is_inside_tree() or not is_instance_valid(pane) or dialog!=route: return
	if route=="profile" and modal_data.name!=data.name: return
	pane.get_child(-1).queue_free()
	var member := Member.new()
	position_at(pane,member,Rect2(40,123,770,634))
	member.setup(self,route,data)
