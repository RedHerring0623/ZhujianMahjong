extends RefCounted

const Characters = preload("res://game/characters.gd")
const Ink = preload("res://ui/ink.gd")
const Art = preload("res://ui/art.gd")
const Faces := {
	"weaver":Rect2(286,92,544,544),
	"drummer":Rect2(294,136,542,542),
	"umbrella":Rect2(222,90,560,560),
	"storyteller":Rect2(252,70,570,570)
}
static var textures := {}

static func portrait(id: int) -> Texture2D:
	var key: String = Characters.ROSTER[id].portrait
	if not textures.has(key):
		textures[key] = load("res://assets/characters/"+key+".webp")
	return textures[key]

static func avatar(canvas: CanvasItem, box: Rect2, id: int) -> void:
	var key: String = Characters.ROSTER[id].portrait
	canvas.draw_texture_rect_region(portrait(id),box,Faces[key])
	canvas.draw_rect(box,Ink.GOLD,false,1.5)

# Small counters use the public state only. The adjoining text also shows
# the deadline for packs with intervals longer than the two drum strokes.
static func mark(canvas: CanvasItem, point: Vector2, status: Dictionary) -> void:
	if not status.has("draws"): return
	var remaining := int(status.draws)
	canvas.draw_circle(point,13,Ink.INK)
	canvas.draw_arc(point,12.5,0,TAU,32,Ink.GOLD,1.2,true)
	if status.kind=="guard_face":
		var width := 3 if remaining else 9
		var top := point-Vector2(0,9)
		canvas.draw_line(top,point+Vector2(0,7),Ink.PAPER,1.5,true)
		canvas.draw_arc(point+Vector2(2,6),2,0,PI,7,Ink.PAPER,1.5,true)
		var rim := point+Vector2(0,4 if remaining else -1)
		canvas.draw_colored_polygon(PackedVector2Array([rim-Vector2(width,0),top,rim+Vector2(width,0)]),Ink.GOLD if remaining else Ink.JADE)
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
