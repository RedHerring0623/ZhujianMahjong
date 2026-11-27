extends Control

const Art = preload("res://ui/art.gd")
var font := SystemFont.new()
var heading := SystemFont.new()

func _ready() -> void:
	font.font_names = PackedStringArray(["Microsoft YaHei UI","PingFang SC","Noto Sans CJK SC"])
	heading.font_names = PackedStringArray(["STZhongsong","SimSun","Noto Serif CJK SC"])
	var skin := Theme.new()
	skin.default_font = font
	skin.default_font_size = 21
	for state in ["normal","hover","pressed","disabled","focus"]:
		var box := StyleBoxFlat.new()
		box.set_corner_radius_all(8)
		box.set_border_width_all(1)
		box.border_color = Art.GOLD if state == "focus" else Art.LINE
		box.bg_color = Color("#285447") if state == "hover" else Color("#193a31")
		box.draw_center = state != "focus"
		box.content_margin_left = 16
		box.content_margin_right = 16
		skin.set_stylebox(state,"Button",box)
	skin.set_color("font_color","Button",Art.IVORY)
	theme = skin

func button(parent: Control, caption: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = caption
	b.custom_minimum_size.y = 47
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func label(parent: Control, caption: String, pt := 22, ink := Color("#eee6d2")) -> Label:
	var l := Label.new()
	l.text = caption
	l.add_theme_font_size_override("font_size",pt)
	l.add_theme_color_override("font_color",ink)
	parent.add_child(l)
	return l

func place(node: Control, x: float, y: float, w: float, h: float) -> void:
	node.position = Vector2(x,y)
	node.size = Vector2(w,h)
