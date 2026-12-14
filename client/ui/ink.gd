extends RefCounted

# Shared ink, mineral pigments and gold inlay. Coordinates are in the 1440 x 900 canvas.
const BRUSH = preload("res://assets/ink/brush.png")
const CHOICE_CUE := preload("res://assets/audio/choice.wav")
const LAKE = preload("res://assets/ink/lake.png")
const GOLD := Color("#e7c887")
const PAPER := Color("#fff1ce")
const INK := Color("#0a2429")
const JADE := Color("#77d2c0")
const CINNABAR := Color("#b53f2c")
const LINE := Color("#826f4b")
const SHADE := Color("#07191d")
const BRUSH_FONTS := ["KaiTi", "STKaiti", "Kaiti SC", "Noto Serif CJK SC", "SimSun"]

static func cue(owner: CanvasItem, clip: AudioStream, volume_db := -7.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var player := AudioStreamPlayer.new()
	player.stream = clip
	player.volume_db = volume_db
	owner.add_child(player)
	owner.visibility_changed.connect(player.queue_free,CONNECT_ONE_SHOT)
	player.finished.connect(player.queue_free)
	player.play()

static func stroke(canvas: CanvasItem, area: Rect2, tint := Color.WHITE) -> void:
	var s := BRUSH.get_size()
	canvas.draw_texture_rect_region(BRUSH,area,Rect2(0,s.y*0.23,s.x,s.y*0.54),tint)

static func diamond(canvas: CanvasItem, point: Vector2, radius: float, color: Color) -> void:
	var x := Vector2(radius,0)
	var y := Vector2(0,radius)
	canvas.draw_colored_polygon(PackedVector2Array([point-x,point-y,point+x,point+y]),color)

static func rule(canvas: CanvasItem, center: Vector2, half_width: float, color: Color, gap := 9.0) -> void:
	for sign_x in [-1,1]:
		var v := Vector2(sign_x,0)
		canvas.draw_line(center+v*gap,center+v*half_width,color,1,true)
		diamond(canvas,center+v*gap,2.8,color)
	if gap <= 9:
		diamond(canvas,center,4,color)

static func panel(canvas: CanvasItem, area: Rect2, fill := Color("#0b262af5"), rim := LINE) -> void:
	canvas.draw_rect(area.grow(3),Color("#020e11a0"))
	canvas.draw_rect(area,fill)
	canvas.draw_rect(area,rim,false,1)
	canvas.draw_rect(area.grow(-6),Color(rim,0.42),false,1)
	for corner: Vector2 in [Vector2(-1,-1),Vector2(-1,1),Vector2(1,1),Vector2(1,-1)]:
		var tip := area.get_center()+corner*(area.size/2-Vector2(6,6))
		var x := Vector2(-corner.x,0)
		var y := Vector2(0,-corner.y)
		canvas.draw_polyline(PackedVector2Array([tip+x*23,tip+x*12,tip+y*12,tip+y*23]),GOLD,1.4,true)
		diamond(canvas,tip,3.8,GOLD)

static func primary_button(b: Button) -> void:
	for state in ["normal","hover","pressed","focus","disabled"]:
		b.add_theme_stylebox_override(state,skin(state,true))
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(state,INK)

static func skin(state: String, primary := false) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(4)
	box.set_border_width_all(2 if state == "focus" else 1)
	box.content_margin_left = 11
	box.content_margin_right = 11
	box.draw_center = state != "focus"
	var hot := state in ["hover","focus","pressed"]
	box.border_color = PAPER if hot else (GOLD if primary else Color("#8c8867"))
	box.bg_color = Color("#17464b") if hot else Color("#103138f5")
	if primary:
		box.bg_color = Color("#ffe3a6") if hot else GOLD
	if state == "pressed":
		box.bg_color = box.bg_color.darkened(0.14)
	if state == "disabled":
		box.bg_color = Color("#0d2529")
		box.border_color = Color("#345354")
	return box
