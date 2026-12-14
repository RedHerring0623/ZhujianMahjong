extends RefCounted

const Art = preload("res://ui/art.gd")
const Tiles = preload("res://game/tiles.gd")
const Ink = preload("res://ui/ink.gd")
const COMPASS = preload("res://assets/ink/compass.png")
const TABLE := Rect2(36,86,1368,577)
const CENTER := Vector2(720,374)
const SCREEN := Rect2(0,0,1440,900)
const DIRECTIONS := [Vector2.DOWN,Vector2.RIGHT,Vector2.UP,Vector2.LEFT]
var calligraphy := SystemFont.new()
var table_light := GradientTexture2D.new()

func _init() -> void:
	calligraphy.font_names = PackedStringArray(Ink.BRUSH_FONTS)
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(0.35,0.56,0.43,0.25), Color(0.35,0.56,0.43,0)])
	table_light.gradient = gradient
	table_light.fill = GradientTexture2D.FILL_RADIAL
	table_light.fill_from = Vector2(0.5,0.46)
	table_light.fill_to = Vector2(1.0,0.46)

static func surround(canvas: CanvasItem) -> void:
	canvas.draw_rect(SCREEN,Ink.SHADE)
	canvas.draw_texture_rect(Ink.LAKE,SCREEN,false,Color(0.46,0.59,0.70,0.29))
	canvas.draw_rect(Rect2(0,0,1440,86),Color("#081d20bf"))
	canvas.draw_line(Vector2(37,78),Vector2(1403,78),Color("#766447"),1)
	canvas.draw_line(Vector2(37,875),Vector2(1403,875),Color("#46605a"),1)

static func masthead(canvas: CanvasItem, heading: Font) -> void:
	Art.box(canvas,Rect2(51,19,41,43),Ink.CINNABAR,4)
	canvas.draw_rect(Rect2(55,23,33,35),Ink.PAPER,false,1)
	Art.centered(canvas,heading,Rect2(51,19,41,43),"竹",29,Ink.PAPER)
	Art.label(canvas,heading,Vector2(105,53),"竹间麻将",36,Ink.PAPER)
	canvas.draw_line(Vector2(267,27),Vector2(267,55),Ink.LINE,1,true)
	Ink.diamond(canvas,Vector2(267,41),3.5,Ink.GOLD)

func paint(canvas: CanvasItem, font: Font, wall: int, dealer: int, turn: int) -> void:
	Ink.panel(canvas,TABLE,Ink.INK,Color("#a88f5b"))
	canvas.draw_texture_rect(Ink.LAKE,TABLE.grow(-7),false)
	canvas.draw_texture_rect(table_light,TABLE.grow(-7),false,Color(0.6,1.0,1.0,0.57))
	_draw_compass(canvas,font,wall,dealer,turn)

# Keep even a long network nickname clear of the adjacent river and badge.
static func player_width(font: Font, title: String) -> float:
	return clampf(font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x,155,202)

static func opponent(canvas: CanvasItem, font: Font, at: Vector2, title: String, active: bool) -> void:
	var width := player_width(font,title)
	var pt := 18
	while pt > 14 and font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x > width:
		pt -= 1
	var area := Rect2(at-Vector2(width/2,17),Vector2(width,34))
	Ink.stroke(canvas,area.grow_individual(23,6,24,5),Color(0.7,0.93,0.95,0.98))
	if active:
		canvas.draw_line(at+Vector2(-width/2,17),at+Vector2(width/2,17),Ink.GOLD,1,true)
		Ink.diamond(canvas,at+Vector2(0,17),3,Ink.GOLD)
	Art.centered(canvas,font,area,title,pt,Ink.GOLD if active else Ink.PAPER)

static func prompts(canvas: CanvasItem, font: Font, last: String, hint: String, active: bool) -> void:
	var width := clampf(font.get_string_size(last,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+73,140,418)
	Ink.stroke(canvas,Rect2(50,592,width,48),Color(0.6,0.85,0.89,0.98))
	Art.label(canvas,font,Vector2(78,622),last,17,Color("#d1e7df"),width-42)
	width = clampf(font.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x+96,171,474)
	var edge := 1392.0
	Ink.stroke(canvas,Rect2(edge-width,588,width,54),Color(0.73,1.1,1.1,0.98))
	var tint := Ink.GOLD if active else Color("#dbdfcb")
	Ink.diamond(canvas,Vector2(edge-width+27,615),4.0,tint)
	Art.centered(canvas,font,Rect2(edge-width+18,588,width-35,54),hint,19,tint)

func draw_bamboo(canvas: CanvasItem, origin: Vector2, direction: int) -> void:
	var ink := Color("#376455")
	for i in range(3):
		var base := origin + Vector2(i * 11, i * 2) * direction
		var step := Vector2(6 + i * 4, -16 + i * 2) * direction
		for joint in range(5-i):
			var node := base + step * joint
			canvas.draw_line(node + step * 0.08, node + step * 0.94, ink, 1.5, true)
			var branch := Vector2(15 if joint % 2 == 0 else -8, -9) * direction
			Art.leaf(canvas, node + step * 0.76, branch, ink)

func _draw_compass(canvas: CanvasItem, font: Font, wall: int, dealer: int, turn: int) -> void:
	for i in range(4):
		var angle := float(i)*PI/2
		canvas.draw_arc(CENTER,94,angle+0.11,angle+PI/2-0.11,30,Color(Ink.GOLD,0.22),1,true)
		Ink.diamond(canvas,CENTER+Vector2.from_angle(angle+PI/4)*94,4,Color(Ink.GOLD,0.62))
	canvas.draw_circle(CENTER+Vector2(0,4),76,Color("#001519c2"),true,-1,true)
	canvas.draw_circle(CENTER,74,Ink.SHADE,true,-1,true)
	canvas.draw_texture_rect(COMPASS,Rect2(CENTER-Vector2(74,74),Vector2(148,148)),false)
	Art.centered(canvas,font,Rect2(678,334,84,54),str(wall),35,Ink.PAPER)
	Art.centered(canvas,font,Rect2(680,382,80,26),"牌墙余张",14,Ink.GOLD)
	for seat in range(4):
		var active := seat == turn
		var p: Vector2 = CENTER + DIRECTIONS[seat]*62
		var r := 16 if active else 14
		canvas.draw_circle(p,r+1,Ink.SHADE,true,-1,true)
		canvas.draw_circle(p,r,Ink.GOLD if active else Ink.INK,true,-1,true)
		canvas.draw_circle(p,r-1,Ink.PAPER if active else Ink.GOLD,false,1.25,true)
		Art.centered(canvas,calligraphy,Rect2(p-Vector2(16,16),Vector2(32,32)),Tiles.WINDS[posmod(seat-dealer,4)],21,Ink.SHADE if active else Ink.PAPER)
		if active:
			var angle: float = DIRECTIONS[seat].angle()
			canvas.draw_arc(CENTER,81,angle-0.29,angle+0.29,18,Ink.GOLD,2,true)
