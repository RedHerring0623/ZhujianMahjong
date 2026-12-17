extends Button

const Ink = preload("res://ui/ink.gd")
const Art = preload("res://ui/art.gd")
const Phone = preload("res://ui/phone.gd")
const ICON = preload("res://assets/augments/refresh.png")
var font: Font
var spent := false
var bonus := false
var busy := false
var angle := 0.0:
	set(value):
		angle = value
		queue_redraw()
var spin: Tween

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for state in ["normal","hover","pressed","disabled","focus","hover_pressed"]:
		add_theme_stylebox_override(state,StyleBoxEmpty.new())
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)

func present(used: bool, locked: bool, rolling: bool, title: String, extra := false) -> void:
	bonus = extra
	spent = used
	disabled = locked or spent
	mouse_default_cursor_shape = CURSOR_ARROW if disabled else CURSOR_POINTING_HAND
	accessibility_name = ("额外刷新 · " if bonus else ("已刷新 · " if spent else "刷新 · "))+title
	if not Phone.active:
		tooltip_text = "额外刷新一次 · 所有已刷位置共享" if bonus else ("这个位置本轮已刷新" if spent else "更换这张海克斯 · 每个位置每轮限一次")
	if rolling!=busy:
		busy = rolling
		if spin:
			spin.kill()
		if busy:
			spin = create_tween().set_loops()
			spin.tween_property(self,"angle",TAU,0.62).from(0.0)
		else:
			angle = 0.0
	queue_redraw()

func _draw() -> void:
	var active := not disabled and (is_hovered() or has_focus())
	var color := Ink.GOLD if busy or not disabled else Color("#87a49f")
	var area := Rect2(Vector2.ZERO,size)
	if button_pressed:
		area = area.grow(-2)
	Ink.panel(self,area,Color("#20453f") if active else Color("#0a2329f4"),Ink.PAPER if active else color)
	var caption := "刷新中" if busy else ("额外刷新" if bonus else ("已刷新" if spent else "刷新"))
	var pt := 27 if Phone.active else 22
	var edge := 49 if Phone.active else 37
	var text_width := font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
	var left := (size.x-text_width-edge-11)*0.5
	draw_set_transform(Vector2(left+edge*0.5,size.y*0.5),angle)
	draw_texture_rect(ICON,Rect2(Vector2.ONE*-edge*0.5,Vector2.ONE*edge),false,Color.WHITE if busy or not disabled else Color(0.66,0.76,0.74,0.55))
	draw_set_transform(Vector2.ZERO)
	Art.centered(self,font,Rect2(left+edge+9,0,text_width+4,size.y),caption,pt,Ink.PAPER if active else color)
