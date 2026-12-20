extends Control

const Art = preload("res://ui/art.gd")
const Ink = preload("res://ui/ink.gd")
const Summit = preload("res://ui/summit.gd")
const Phone = preload("res://ui/phone.gd")
const Icons = preload("res://assets/teahouse/icons.svg")
const GLYPHS := ["search","refresh","plus","close","lock","copy","chat","person","friends","letter","gear","play","quick","back","exit","crown","bots","pin","flag","history","cup","expand","face","ready","add","rank","send","notice","hint","sort","tiles","ban"]
var font := SystemFont.new()
var heading := SystemFont.new()

static func icon(key: String) -> AtlasTexture:
	var index := GLYPHS.find(key)
	assert(index >= 0)
	var texture := AtlasTexture.new()
	texture.atlas = Icons
	texture.region = Rect2(index%8*64,floori(index/8.0)*64,64,64)
	texture.filter_clip = true
	return texture

func _ready() -> void:
	font.font_names = PackedStringArray(["Microsoft YaHei UI","PingFang SC","Noto Sans CJK SC"])
	heading.font_names = PackedStringArray(Ink.BRUSH_FONTS)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var skin := Theme.new()
	skin.default_font = font
	skin.default_font_size = 29 if Phone.active else 21
	for state in ["normal","hover","pressed","disabled","focus"]:
		skin.set_stylebox(state,"Button",Ink.skin(state))
	skin.set_color("font_color","Button",Art.IVORY)
	skin.set_color("font_hover_color","Button",Ink.PAPER)
	skin.set_color("font_focus_color","Button",Ink.PAPER)
	skin.set_color("font_disabled_color","Button",Color("#80928e"))
	var field := Ink.skin("normal")
	field.bg_color = Color("#061c21")
	field.border_color = Color("#476761")
	skin.set_stylebox("normal","LineEdit",field)
	skin.set_stylebox("focus","LineEdit",Ink.skin("focus"))
	skin.set_color("font_color","LineEdit",Ink.PAPER)
	skin.set_color("caret_color","LineEdit",Ink.GOLD)
	theme = skin

func button(parent: Control, caption: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size.y = 82 if Phone.active and parent is BoxContainer else 47
	if Phone.active and parent is BoxContainer:
		b.custom_minimum_size.x = 120
		b.clip_text = true
	if Phone.active and parent is HFlowContainer:
		Art.phone_action(b,font)
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func label(parent: Control, caption: String, pt := 22, ink := Color("#eee6d2")) -> Label:
	var l := Label.new()
	l.text = caption
	if Phone.active and parent is BoxContainer:
		pt = maxi(27,pt)
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if pt >= 28:
		l.add_theme_font_override("font",heading)
	l.add_theme_font_size_override("font_size",pt)
	l.add_theme_color_override("font_color",ink)
	parent.add_child(l)
	return l

func place(node: Control, x: float, y: float, w: float, h: float) -> void:
	node.position = Vector2(x,y)
	node.size = Vector2(w,h)

func difficulty_button(parent: Control, level: int, save: Callable) -> Button:
	var b := Button.new()
	b.name = "BotDifficulty"
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(172,72 if Phone.active else 48)
	b.add_theme_font_size_override("font_size",22 if Phone.active else 21)
	b.tooltip_text = "设置本房间的人机难度"
	b.pressed.connect(func():
		var message := "「一般」多等到 8 番，「困难」会择机胡小牌。\n"
		message += "本房间下次开局时生效，五局内固定。"
		Phone.dialog(self,"人机难度",message,[
			["一般",_select_level.bind(b,0,save)],["困难",_select_level.bind(b,1,save)]],"取消"))
	parent.add_child(b)
	_show_level(b,level)
	return b

func _show_level(b: Button, level: int) -> void:
	b.text = "人机难度 · "+preload("res://game/round.gd").difficulty_name(level)
	b.add_theme_color_override("font_color",Ink.GOLD if level else Art.IVORY)

func _select_level(b: Button, level: int, save: Callable) -> void:
	if save.call(level):
		_show_level(b,level)
	else:
		Phone.dialog(self,"人机难度未保存","请检查设备存储空间后重试。",[],"返回")

func switch_button(parent: Control, enabled: bool, changed: Callable) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = enabled
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(219,80 if Phone.active else 52)
	b.add_theme_font_size_override("font_size",26 if Phone.active else 23)
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.draw.connect(func():
		var center := b.size-Vector2(51,b.size.y/2)
		var on := b.button_pressed
		Art.box(b,Rect2(center-Vector2(33,17),Vector2(66,34)),Ink.JADE if on else Ink.SHADE,17,Ink.JADE if on else Art.LINE)
		b.draw_circle(center+Vector2(15 if on else -15,0),12,Ink.INK if on else Art.DIM,true,-1,true))
	b.toggled.connect(changed)
	parent.add_child(b)
	return b

func character_switch(parent: Control, enabled: bool, changed: Callable) -> Button:
	var b := switch_button(parent,enabled,changed)
	b.name = "CharacterSwitch"
	b.text = "启用角色"
	b.tooltip_text = "先选角色再选海克斯，五局固定，每局可用一次主动技能。"
	return b
