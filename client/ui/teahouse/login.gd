extends "res://ui/menu_style.gd"

# Credentials live on the session. This form never stores a second copy on disk.
var session
var wide := false
var width := 0.0
var inset := 0.0

func setup(owner_page) -> void:
	session = owner_page
	wide = Phone.active
	width = 718 if wide else 544
	inset = 48 if wide else 47
	var registration: bool = session.registering
	var height := (776 if registration else 683) if wide else (776 if registration else 678)
	position = Vector2(Phone.bounds().position.x+68 if wide else 91,(882-height)/2.0)
	size = Vector2(width,height)
	var title := label(self,"竹间茶楼",59,Ink.PAPER)
	place(title,inset,30,277,80)
	var stamp := label(self,"联\n机",19,Ink.PAPER)
	stamp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stamp.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	place(stamp,inset+255,41,33,57)
	var back := button(self,"返回登录" if registration else "返回主菜单",session._toggle_registration if registration else session._menu)
	back.add_theme_font_size_override("font_size",24 if wide else 18)
	place(back,width-inset-(167 if wide else 130),38 if wide else 46,167 if wide else 130,75 if wide else 48)
	place(label(self,"邀请码注册" if registration else "登录牌桌",32,Ink.GOLD),inset,151,width-inset*2,54)
	var address: String = session.endpoint.trim_prefix("https://").trim_prefix("http://")
	var location := Rect2(inset+147,140 if wide else 147,width-inset*2-147,70 if wide else 55)
	if registration:
		var current := label(self,address,23 if wide else 17,Art.DIM)
		current.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		current.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		current.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		current.position = location.position
		current.size = location.size
	else:
		var server := button(self,"换服  ·  "+address,session.configure_server.bind(true))
		server.name = "ServerAddress"
		server.accessibility_name = "切换服务器"
		server.tooltip_text = "切换服务器　"+session.endpoint
		server.clip_text = true
		server.add_theme_font_size_override("font_size",24 if wide else 17)
		server.position = location.position
		server.size = location.size
	var name_entry := _field("用户名",session.account,213,false,func(v): session.account = v)
	var pass_entry := _field("密码","",346,true,func(v): session.secret = v)
	pass_entry.text = session.secret
	if registration:
		pass_entry.placeholder_text = "至少 8 位"
		var code := _field("一次性邀请码",session.invite,479,false,func(v): session.invite = v)
		pass_entry.text_submitted.connect(func(_v): code.grab_focus())
		code.text_submitted.connect(_enter)
	else:
		pass_entry.text_submitted.connect(_enter)
	if not wide and ClassDB.class_exists(session.LOGIN_STORE):
		var remember := CheckBox.new()
		remember.text = "在这台电脑上记住用户名和密码"
		remember.add_theme_font_size_override("font_size",18)
		for state in ["normal","hover","pressed","hover_pressed"]:
			remember.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		remember.add_theme_icon_override("unchecked",preload("res://assets/ink/unchecked.svg"))
		remember.add_theme_icon_override("checked",preload("res://assets/ink/checked.svg"))
		remember.button_pressed = session.remember_login
		remember.toggled.connect(session._toggle_remember.bind(remember))
		add_child(remember)
		place(remember,inset-5,599 if registration else 459,width-2*inset,42)
	name_entry.text_submitted.connect(func(_v): pass_entry.grab_focus())
	var enter := button(self,"注册并登录" if registration else "登录",_enter)
	Ink.primary_button(enter)
	enter.add_theme_font_size_override("font_size",30 if wide else 25)
	place(enter,inset,height-(128 if wide else 108) if registration else (488 if wide else 515),width-inset*2,83 if wide else 64)
	if not registration:
		var register := button(self,"使用邀请码注册",session._toggle_registration)
		register.flat = true
		register.add_theme_color_override("font_color",Ink.GOLD)
		register.add_theme_font_size_override("font_size",25 if wide else 19)
		place(register,inset,583 if wide else 589,width-inset*2,72 if wide else 56)

func _field(title: String, value: String, y: float, hide: bool, changed: Callable) -> LineEdit:
	place(label(self,title,24 if wide else 19,Color("#c3d2c7")),inset,y,width-2*inset,37)
	var field := LineEdit.new()
	field.accessibility_name = title
	field.text = value
	field.secret = hide
	field.max_length = 128 if hide else (20 if title=="用户名" else 32)
	field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD if hide else LineEdit.KEYBOARD_TYPE_DEFAULT
	field.clear_button_enabled = true
	field.text_changed.connect(changed)
	add_child(field)
	place(field,inset,y+43,width-inset*2,77 if wide else 63)
	return field

func _enter(_value := "") -> void:
	if not session.pending.is_empty():
		return
	get_viewport().gui_release_focus()
	session.request("register" if session.registering else "login",{"name":session.account,"password":session.secret,"invite":session.invite})

func _draw() -> void:
	Ink.panel(self,Rect2(Vector2.ZERO,size),Color("#09282bea"))
	Ink.rule(self,Vector2(width*0.5,132),width*0.5-inset,Ink.LINE)
	Art.box(self,Rect2(inset+255,41,33,57),Ink.CINNABAR,4,Ink.GOLD)
