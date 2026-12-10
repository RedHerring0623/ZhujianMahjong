extends RefCounted

const Art = preload("res://ui/art.gd")
const Layout = preload("res://ui/table_layout.gd")
const LAND := 0.72

# The rules remove the last matching copy, which can be the first of a double throw.
static func origin(old: Array, current: Array, face: int, seat: int) -> Dictionary:
	if old.size() != current.size() + 1:
		return {}
	var index := PackedInt32Array(old).rfind(face)
	if index < 0:
		return {}
	var remaining := PackedInt32Array(old)
	remaining.remove_at(index)
	if remaining != PackedInt32Array(current):
		return {}
	return {"seat":seat,"index":index,"count":old.size(),"rect":Layout.river_slot(seat,index,old.size())}

static func paint(canvas: CanvasItem, font: Font, event: Dictionary, t: float) -> void:
	var source: Rect2 = event.pung.rect
	var slot: Rect2 = event.slot
	var spacing := Vector2(slot.size.x + 1, 0)
	var dest := Rect2(slot.position + spacing,slot.size)
	var face := int(event.tiles[0])
	var travel := smoothstep(0.17,LAND,t)
	var lift := sin(PI * travel)
	var pos := source.get_center().lerp(dest.get_center(),travel) - Vector2(0,32*lift)
	var size := source.size.lerp(slot.size,travel) + Vector2(9,13)*lift
	var flying := Rect2(pos-size*0.5,size)
	if t < 0.30:
		var bright := 1 - smoothstep(0.15,0.30,t)
		canvas.draw_rect(source.grow(2),Color(Art.GOLD,bright),false,2,true)
	if t > 0.18:
		var open := smoothstep(0.18,0.42,t)
		var close := smoothstep(0.43,0.85,t)
		for side: int in [-1,1]:
			var pair_size := slot.size * Vector2(maxf(0.07,open),1)
			var center := dest.get_center() + side * (spacing + Vector2(7*(1-close),0))
			var tile := Rect2(center - pair_size/2,pair_size)
			Art.face(canvas,tile,face)
	Art.face(canvas,flying,face)
	if t > 0.20:
		var anchor := pos + Vector2(lerpf(size.x/2+19,slot.size.x*1.5+22,travel),0)
		var seal := Rect2(anchor-Vector2(15,13),Vector2(30,26))
		Art.box(canvas,seal,Color("#8e4834"),5,Art.GOLD)
		Art.centered(canvas,font,seal,"碰",18,Art.IVORY)
