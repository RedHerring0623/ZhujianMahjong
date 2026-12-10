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

static func claim_origin(old: Array, current: Array, tiles: Array, kind: String, seat: int) -> Dictionary:
	var faces := PackedInt32Array(tiles)
	# A chow's claimed tile may be the low, middle or high member of the run.
	for i in range(faces.size() if kind == "chow" else 1):
		var source := origin(old,current,faces[i],seat)
		if not source.is_empty():
			source.member = i if kind == "chow" else (3 if kind == "kong" else 1)
			return source
	return {}

static func _seal(canvas: CanvasItem, font: Font, center: Vector2, text: String, color: Color) -> void:
	var width := 30 if text.length() == 1 else 48
	var seal := Rect2(center - Vector2(width,26)*0.5,Vector2(width,26))
	Art.box(canvas,seal,color,5,Art.GOLD)
	Art.centered(canvas,font,seal,text,18,Art.IVORY)

static func paint_claim(canvas: CanvasItem, font: Font, event: Dictionary, t: float) -> void:
	var source: Rect2 = event.claim.rect
	var slot: Rect2 = event.slot
	var spacing := Vector2(slot.size.x + 1, 0)
	var member := int(event.claim.member)
	var dest := Rect2(slot.position + member * spacing,slot.size)
	var travel := smoothstep(0.17,LAND,t)
	var lift := sin(PI * travel)
	var pos := source.get_center().lerp(dest.get_center(),travel) - Vector2(0,32*lift)
	var size := source.size.lerp(slot.size,travel) + Vector2(9,13)*lift
	if t < 0.30:
		canvas.draw_rect(source.grow(2),Color(Art.GOLD,1-smoothstep(0.15,0.30,t)),false,2,true)
	if t > 0.18:
		var close := smoothstep(0.43,0.85,t)
		for i in range(event.tiles.size()):
			if i == member: continue
			var start := 0.18 + (0.05*i if event.meld_kind == "chow" else 0.0)
			var open := smoothstep(start,start+0.24,t)
			var tile_size := slot.size * Vector2(maxf(0.07,open),1)
			var center := dest.get_center() + (i-member)*spacing + Vector2(signi(i-member)*7*(1-close),0)
			Art.face(canvas,Rect2(center-tile_size/2,tile_size),int(event.tiles[i]))
	Art.face(canvas,Rect2(pos-size*0.5,size),int(event.tiles[member]))
	if t > 0.20:
		var text: String = {"pung":"碰","chow":"吃","kong":"明杠"}[event.meld_kind]
		var pad := 28.0 if text.length() > 1 else 19.0
		var right_edge: float = (event.tiles.size()-1-member)*spacing.x + slot.size.x/2
		var anchor := pos + Vector2(lerpf(size.x/2+pad,right_edge+pad,travel),0)
		_seal(canvas,font,anchor,text,Color("#286153") if event.meld_kind == "chow" else Color("#8e4834"))

static func paint_own_kong(canvas: CanvasItem, font: Font, event: Dictionary, t: float) -> void:
	var slot: Rect2 = event.slot
	var added: bool = event.meld_kind == "added"
	var close := smoothstep(0.12,LAND,t)
	var spacing := Vector2(slot.size.x+1,0)
	for i in range(4):
		var rect := Rect2(slot.position+i*spacing,slot.size)
		if added:
			if i < 3:
				var previous: Rect2 = event.get("old_slot",slot)
				rect.position = previous.position.lerp(slot.position,close)+i*spacing
			else:
				# Only the fourth tile lifts in. The original pung remains on the felt.
				rect.position += Vector2(8,-27)*(1-close)
		else:
			rect.position.x += (i-1.5)*8*(1-close)
			rect.position.y -= (1-close)*7
			# Match the settled meld throughout: outer tiles never show their faces.
			if Art.meld_back(i,4,true):
				Art.back(canvas,rect)
				continue
			var flip := smoothstep(0.16+0.05*i,LAND,t)
			var width := rect.size.x * maxf(0.06,absf(cos(PI*flip)))
			rect.position.x += (rect.size.x-width)/2
			rect.size.x = width
			if flip < 0.5:
				Art.back(canvas,rect)
				continue
		Art.face(canvas,rect,int(event.tiles[i]))
	var anchor := slot.position + Vector2(4*spacing.x+26,slot.size.y/2)
	if event.get("next_in_row",false):
		anchor = slot.position + Vector2(2*spacing.x,-17)
	_seal(canvas,font,anchor,"补杠" if added else "暗杠",Color("#705434"))
