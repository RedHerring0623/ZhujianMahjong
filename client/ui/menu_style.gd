extends Control

const Art = preload("res://ui/art.gd")
const Ink = preload("res://ui/ink.gd")
const Summit = preload("res://ui/summit.gd")
const Phone = preload("res://ui/phone.gd")
var font := SystemFont.new()
var heading := SystemFont.new()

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
