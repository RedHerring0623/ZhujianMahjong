extends RefCounted

const Art = preload("res://ui/art.gd")
const Tiles = preload("res://game/tiles.gd")
const Ink = preload("res://ui/ink.gd")
const Phone = preload("res://ui/phone.gd")
const Scenery = preload("res://ui/table_scenery.gd")
const COMPASS = preload("res://assets/ink/compass.png")
const TABLE := Scenery.TABLE
const CENTER := Vector2(720,374)
const SCREEN := Rect2(0,0,1440,900)
const DIRECTIONS := [Vector2.DOWN,Vector2.RIGHT,Vector2.UP,Vector2.LEFT]
var calligraphy := SystemFont.new()
var table_light := GradientTexture2D.new()
var layer: Node2D
var weather: Scenery
var playing := false
var backdrop_screen := Rect2()
var backdrop_area := Rect2()
var backdrop_texture: Texture2D

func _init() -> void:
	calligraphy.font_names = PackedStringArray(Ink.BRUSH_FONTS)
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(0.35,0.56,0.43,0.25), Color(0.35,0.56,0.43,0)])
	table_light.gradient = gradient
	table_light.fill = GradientTexture2D.FILL_RADIAL
	table_light.fill_from = Vector2(0.5,0.46)
	table_light.fill_to = Vector2(1.0,0.46)

func mount(board: Control) -> void:
	# Both the still and weather precede everything painted in the board's
	# own draw pass, including the discard marker and all public information.
	layer = Node2D.new()
	layer.name = "TableBackground"
	layer.show_behind_parent = true
	layer.draw.connect(_backdrop)
	board.add_child(layer)
	weather = Scenery.new()
	layer.add_child(weather)

func update_scene(at_table: bool, effects: bool) -> void:
	weather.visible = at_table and effects
	# A move changes the pieces and prompts, but rarely the table beneath them.
	var texture := Scenery.background()
	var area := Scenery.bounds()
	if playing==at_table and backdrop_screen==Phone.screen and backdrop_area==area and backdrop_texture==texture:
		return
	playing = at_table
	backdrop_screen = Phone.screen
	backdrop_area = area
	backdrop_texture = texture
	weather.queue_redraw()
	layer.queue_redraw()

func _backdrop() -> void:
	surround(layer)
	if playing:
		surface(layer)

static func surround(canvas: CanvasItem) -> void:
	canvas.draw_rect(Phone.screen,Ink.SHADE)
	canvas.draw_texture_rect(Scenery.background(),Phone.screen,false,Color(0.46,0.59,0.70,0.29))
	if Phone.active:
		canvas.draw_rect(Rect2(Phone.screen.position,Vector2(Phone.screen.size.x,92-Phone.screen.position.y)),Color("#081d20bf"))
		return
	canvas.draw_rect(Rect2(0,0,1440,86),Color("#081d20bf"))
	canvas.draw_line(Vector2(37,78),Vector2(1403,78),Color("#766447"),1)
	canvas.draw_line(Vector2(37,875),Vector2(1403,875),Color("#46605a"),1)

static func masthead(canvas: CanvasItem, heading: Font) -> void:
	if Phone.active:
		var x := 32-Phone.extra
		Art.box(canvas,Rect2(x,21,48,48),Ink.CINNABAR,5)
		canvas.draw_rect(Rect2(x+4,25,40,40),Ink.PAPER,false,1)
		Art.centered(canvas,heading,Rect2(x,21,48,48),"竹",32,Ink.PAPER)
		Art.label(canvas,heading,Vector2(x+62,58),"竹间麻将",35,Ink.PAPER)
		Ink.diamond(canvas,Vector2(x+227,45),4,Ink.GOLD)
		return
	Art.box(canvas,Rect2(51,19,41,43),Ink.CINNABAR,4)
	canvas.draw_rect(Rect2(55,23,33,35),Ink.PAPER,false,1)
	Art.centered(canvas,heading,Rect2(51,19,41,43),"竹",29,Ink.PAPER)
	Art.label(canvas,heading,Vector2(105,53),"竹间麻将",36,Ink.PAPER)
	canvas.draw_line(Vector2(267,27),Vector2(267,55),Ink.LINE,1,true)
	Ink.diamond(canvas,Vector2(267,41),3.5,Ink.GOLD)

func surface(canvas: CanvasItem) -> void:
	var area := Scenery.bounds()
	Ink.panel(canvas,area,Ink.INK,Color("#a88f5b"))
	Scenery.paint(canvas,Scenery.background(),area.grow(-7))
	canvas.draw_texture_rect(table_light,area.grow(-7),false,Color(0.6,1.0,1.0,0.57))

# Keep even a long network nickname clear of the adjacent river and badge.
static func player_width(font: Font, title: String) -> float:
	if Phone.active:
		return clampf(font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,24).x,200,224+Phone.extra*0.32)
	return clampf(font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x,155,202)

static func opponent(canvas: CanvasItem, font: Font, at: Vector2, title: String, active: bool) -> void:
	var width := player_width(font,title)
	var pt := 24 if Phone.active else 18
	while pt > 14 and font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x > width:
		pt -= 1
	var area := Rect2(at-Vector2(width/2,17),Vector2(width,34))
	Ink.stroke(canvas,area.grow_individual(23,6,24,5),Color(0.7,0.93,0.95,0.98))
	if active:
		canvas.draw_line(at+Vector2(-width/2,17),at+Vector2(width/2,17),Ink.GOLD,1,true)
		Ink.diamond(canvas,at+Vector2(0,17),3,Ink.GOLD)
	Art.centered(canvas,font,area,title,pt,Ink.GOLD if active else Ink.PAPER)

static func phone_header(canvas: CanvasItem, font: Font, title: String, wildcard: int, sealed := false) -> void:
	var x := 280-Phone.extra
	Art.label(canvas,font,Vector2(x,54),title,25,Ink.PAPER,347+Phone.extra)
	if wildcard >= 0:
		Art.face(canvas,Rect2(644,14,45,61),wildcard)
		Art.label(canvas,font,Vector2(699,54),("封印 · " if sealed else "癞子 · ") + Tiles.title(wildcard),24,Ink.GOLD)

static func prompts(canvas: CanvasItem, font: Font, last: String, hint: String, active: bool) -> void:
	if Phone.active:
		var available := 430+Phone.extra
		for side in range(2):
			var caption := last if side==0 else hint
			var pt := 24
			while pt>18 and font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>available-52:
				pt -= 1
			var span := clampf(font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x+66,175,available)
			var x := 37-Phone.extra if side==0 else 1403+Phone.extra-span
			var region := Rect2(x,551,span,59)
			Ink.stroke(canvas,region,Color(0.65,1.0,0.97))
			var tint := Ink.GOLD if active and side==1 else Ink.PAPER
			Art.centered(canvas,font,region.grow_individual(-18,0,-18,0),caption,pt,tint)
		return
	var width := clampf(font.get_string_size(last,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+73,140,418)
	Ink.stroke(canvas,Rect2(50,592,width,48),Color(0.6,0.85,0.89,0.98))
	Art.label(canvas,font,Vector2(78,622),last,17,Color("#d1e7df"),width-42)
	width = clampf(font.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x+96,171,474)
	var edge := 1392.0
	Ink.stroke(canvas,Rect2(edge-width,588,width,54),Color(0.73,1.1,1.1,0.98))
	var tint := Ink.GOLD if active else Color("#dbdfcb")
	Ink.diamond(canvas,Vector2(edge-width+27,615),4.0,tint)
	Art.centered(canvas,font,Rect2(edge-width+18,588,width-35,54),hint,19,tint)

func compass(canvas: CanvasItem, font: Font, wall: int, dealer: int, turn: int) -> void:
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
