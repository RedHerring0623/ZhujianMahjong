extends RefCounted

const Characters = preload("res://game/characters.gd")
const Ink = preload("res://ui/ink.gd")
const Art = preload("res://ui/art.gd")
const Faces := {
	"weaver":Rect2(286,92,544,544),
	"drummer":Rect2(294,136,542,542),
	"umbrella":Rect2(222,90,560,560),
	"storyteller":Rect2(252,70,570,570),
	"chime":Rect2(272,82,552,552)
}
static var textures := {}
static var last_win: Texture2D
static var last_winner := 0

static func portrait(id: int) -> Texture2D:
	var key: String = Characters.ROSTER[id].portrait
	if not textures.has(key):
		textures[key] = load("res://assets/characters/"+key+".webp")
	return textures[key]

static func pose(id: int, victory := false) -> Texture2D:
	var key: String = Characters.ROSTER[id].portrait
	if victory:
		if id != last_winner:
			last_win = load("res://assets/characters/poses/"+key+"_victory.webp")
			last_winner = id
		return last_win
	if not textures.has(key+"_action"):
		textures[key+"_action"] = load("res://assets/characters/poses/"+key+"_action.webp")
	return textures[key+"_action"]

static func wash(canvas: CanvasItem, rect: Rect2, top: Color, bottom: Color) -> void:
	canvas.draw_polygon(PackedVector2Array([rect.position,Vector2(rect.end.x,rect.position.y),rect.end,
		Vector2(rect.position.x,rect.end.y)]),PackedColorArray([top,top,bottom,bottom]))

static func active_card(canvas: CanvasItem, id: int) -> void:
	var pigment := Color(Characters.ROSTER[id].color)
	var image := pose(id)
	var box := Rect2(0,0,300,400)
	canvas.draw_texture_rect_region(Ink.LAKE,box,Rect2(Vector2.ZERO,Vector2(Ink.LAKE.get_height()*0.75,Ink.LAKE.get_height())))
	wash(canvas,box,Color(pigment,0.46),Color(Ink.INK,0.88))
	var moon := Vector2(148,166)
	canvas.draw_circle(moon,128,Color(Ink.GOLD,0.15),true,-1,true)
	for radius in [122,129,142]:
		canvas.draw_arc(moon,radius,0,TAU,96,Color(Ink.GOLD,0.62),1.3,true)
	for i in 19:
		var p := moon+Vector2.from_angle(i*TAU/19)*135
		Ink.diamond(canvas,p,3 if i%3 else 5,Ink.GOLD)
	# Keep the prop and the eyes in the crop, even on the two wide poses.
	var width := image.get_height()*300.0/348
	var pan := 0.95 if id==2 else (0.1 if id==1 else 0.5)
	var source := Rect2((image.get_width()-width)*pan,0,width,image.get_height())
	canvas.draw_texture_rect_region(image,Rect2(0,52,300,348),source)
	wash(canvas,Rect2(0,362,300,38),Color(Ink.INK,0),Color(Ink.INK,0.5))

static func avatar(canvas: CanvasItem, box: Rect2, id: int) -> void:
	var key: String = Characters.ROSTER[id].portrait
	canvas.draw_texture_rect_region(portrait(id),box,Faces[key])
	canvas.draw_rect(box,Ink.GOLD,false,1.5)

# Small counters use the public state only. The adjoining text also shows
# the deadline for packs with intervals longer than the two drum strokes.
static func mark(canvas: CanvasItem, point: Vector2, status: Dictionary) -> void:
	if not status.has("draws") and not status.has("earned") and not (status.used and status.kind=="river_complement"):
		return
	var remaining := int(status.get("draws",0))
	canvas.draw_circle(point,13,Ink.INK)
	canvas.draw_arc(point,12.5,0,TAU,32,Ink.GOLD,1.2,true)
	if status.has("earned"):
		Ink.diamond(canvas,point,9,Ink.CINNABAR)
		canvas.draw_line(point-Vector2(5,0),point+Vector2(5,0),Ink.PAPER,2,true)
		canvas.draw_line(point-Vector2(0,5),point+Vector2(0,5),Ink.PAPER,2,true)
	elif status.kind=="river_complement":
		Ink.diamond(canvas,point,9,Ink.GOLD)
		Ink.diamond(canvas,point,6,Ink.INK)
		canvas.draw_line(point-Vector2(9,-4),point+Vector2(9,-4),Ink.JADE,2,true)
	elif status.kind=="guard_face":
		var width := 3 if remaining else 9
		var top := point-Vector2(0,9)
		canvas.draw_line(top,point+Vector2(0,7),Ink.PAPER,1.5,true)
		canvas.draw_arc(point+Vector2(2,6),2,0,PI,7,Ink.PAPER,1.5,true)
		var rim := point+Vector2(0,4 if remaining else -1)
		canvas.draw_colored_polygon(PackedVector2Array([rim-Vector2(width,0),top,rim+Vector2(width,0)]),Ink.GOLD if remaining else Ink.JADE)
		if not remaining:
			for side in [-1,1]:
				canvas.draw_line(top,rim+Vector2(4*side,0),Ink.INK,1,true)
	elif status.kind=="show_chow":
		canvas.draw_circle(point,3,Ink.CINNABAR)
		for i in mini(2,remaining):
			canvas.draw_arc(point,5.5+i*3,0,TAU,24,Ink.GOLD,1.6,true)

static func line(canvas: CanvasItem, face: Font, area: Rect2, text: String, pt: int, ink: Color, center := false) -> void:
	while pt>14 and face.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>area.size.x:
		pt-=1
	if center:
		Art.centered(canvas,face,area,text,pt,ink)
	else:
		Art.label(canvas,face,Vector2(area.position.x,area.get_center().y+(face.get_ascent(pt)-face.get_descent(pt))/2),text,pt,ink,area.size.x)
