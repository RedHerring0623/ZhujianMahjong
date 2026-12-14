extends Button

const Art = preload("res://ui/art.gd")
const Ink = preload("res://ui/ink.gd")
enum Mode { SOLO, HEX, ONLINE, TRIAL, GALLERY }
var mode: Mode
var emphasis := 0.0

func _ready() -> void:
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	# Keep the actual caption for keyboard navigation and accessibility.
	for state in ["normal","hover","pressed","focus","hover_pressed"]:
		add_theme_stylebox_override(state,StyleBoxEmpty.new())
	for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_hover_pressed_color"]:
		add_theme_color_override(state,Color.TRANSPARENT)
	for change in [mouse_entered,mouse_exited,focus_entered,focus_exited]:
		change.connect(set_process.bind(true))
	set_process(false)

func _process(delta: float) -> void:
	var target := 1.0 if is_hovered() or has_focus() else 0.0
	emphasis = move_toward(emphasis,target,delta*6)
	queue_redraw()
	set_process(emphasis != target)

func _draw() -> void:
	var y := size.y/2
	var tint := Color.WHITE.lerp(Color(1.5,1.8,1.7),emphasis)
	var center := Vector2(size.x/2,y)
	var zoom := 0.97 if is_pressed() else 1.0+emphasis*0.044
	draw_set_transform(center*(1.0-zoom),0,Vector2.ONE*zoom)
	Ink.stroke(self,Rect2(Vector2(-8,-5),size+Vector2(16,10)),tint)
	var ink := Ink.GOLD.lerp(Color("#fff5c4"),emphasis)
	draw_line(Vector2(102,y-13),Vector2(102,y+13),Color(ink,0.54),1,true)
	var caption := Rect2(108,0,size.x-198,size.y)
	var brush := get_theme_font("font")
	var pt := 30
	while pt > 20 and brush.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x > caption.size.x:
		pt -= 1
	Art.centered(self,brush,caption,text,pt,Ink.PAPER)
	var tip := Vector2(size.x-60+emphasis*13,y)
	draw_line(tip-Vector2(22,0),tip,ink,1.3,true)
	Ink.diamond(self,tip,4.5,ink)
	if emphasis > 0.0:
		Ink.diamond(self,Vector2(20,y),5,Color(ink,emphasis))
	draw_set_transform(Vector2(71,y),0,Vector2.ONE)
	match mode:
		Mode.SOLO:
			# A pair of bamboo tiles.
			draw_rect(Rect2(-8,-14,19,26),ink,false,1.7)
			draw_polyline(PackedVector2Array([Vector2(-12,-7),Vector2(-15,13),Vector2(3,16)]),ink,1.5,true)
			draw_line(Vector2(0,8),Vector2(2,-9),ink,1.6,true)
			Art.leaf(self,Vector2(1,-4),Vector2(7,-3),ink)
			Art.leaf(self,Vector2(1,1),Vector2(-6,-5),ink)
		Mode.HEX:
			for i in range(3):
				var origin := Vector2.UP.rotated(i*TAU/3)*9
				var outline := PackedVector2Array()
				for j in range(7):
					outline.append(origin+Vector2.UP.rotated(j*PI/3)*7.5)
				draw_polyline(outline,ink,1.7,true)
				Ink.diamond(self,origin,3,ink)
		Mode.ONLINE:
			for i in range(4):
				var corner := Vector2.from_angle(i*PI/2)*12
				draw_line(corner,corner.rotated(PI/2),ink,1.6,true)
				Ink.diamond(self,corner,4.2,ink)
			draw_circle(Vector2.ZERO,3.5,ink,true,-1,true)
		Mode.TRIAL:
			var hex := PackedVector2Array()
			for i in range(7):
				hex.append(Vector2.UP.rotated(i*PI/3)*15)
			draw_polyline(hex,ink,1.8,true)
			var star := PackedVector2Array()
			for i in range(8):
				star.append(Vector2.UP.rotated(i*PI/4)*(10 if i%2 == 0 else 3.8))
			draw_colored_polygon(star,ink)
		Mode.GALLERY:
			draw_circle(Vector2.ZERO,15,ink,false,1.7,true)
			draw_colored_polygon(PackedVector2Array([Vector2(-4,-8),Vector2(8,0),Vector2(-4,8)]),ink)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
