extends RefCounted

const Art = preload("res://ui/art.gd")
const Effects = preload("res://ui/table_effects.gd")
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

static func paint_claim(canvas: CanvasItem, event: Dictionary, t: float) -> void:
	var source: Rect2 = event.claim.rect
	var slot: Rect2 = event.slot
	var spacing := Vector2(slot.size.x + 1, 0)
	var member := int(event.claim.member)
	var dest := Rect2(slot.position + member * spacing,slot.size)
	var flight := (t-0.17)/(LAND-0.17)
	var travel := smoothstep(0,1,flight)
	var lift := sin(PI * travel)
	var color := Effects.MINT if event.meld_kind == "chow" else Effects.GOLD
	var pos := Effects.arc(source.get_center(),dest.get_center(),clampf(flight,0,1),36)
	Effects.trail(canvas,source.get_center(),dest.get_center(),flight,36,color)
	var middle: Vector2 = slot.get_center()+spacing*(event.tiles.size()-1)*0.5
	Effects.impact(canvas,middle,(t-LAND)/(1-LAND),color,1.4)
	var size := source.size.lerp(slot.size,travel) + Vector2(9,13)*lift
	if t < 0.30:
		canvas.draw_rect(source.grow(2),Color(Art.GOLD,1-smoothstep(0.15,0.30,t)),false,2,true)
	if t > 0.18:
		var close := smoothstep(0.43,0.85,t)
		for i in range(event.tiles.size()):
			if i == member: continue
			var start := 0.18 + (0.05*i if event.meld_kind == "chow" else 0.0)
			var open := smoothstep(start,start+0.24,t)
			var center := dest.get_center() + (i-member)*spacing + Vector2(signi(i-member)*7*(1-close),0)
			var rect := Rect2(center-slot.size/2,slot.size)
			Art.turn_tile(canvas,rect,int(event.tiles[i]),open,false,open >= 1)
	canvas.draw_set_transform(pos,0.18*lift)
	Art.turn_tile(canvas,Rect2(-size/2,size),int(event.tiles[member]),1,false,lift < 0.01)
	canvas.draw_set_transform(Vector2.ZERO)

static func paint_own_kong(canvas: CanvasItem, event: Dictionary, t: float) -> void:
	var slot: Rect2 = event.slot
	var added: bool = event.meld_kind == "added"
	var close := smoothstep(0.12,LAND,t)
	var spacing := Vector2(slot.size.x+1,0)
	Effects.impact(canvas,slot.get_center()+spacing*1.5,(t-LAND)/(1-LAND),Effects.GOLD,1.55)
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
			Art.turn_tile(canvas,rect,int(event.tiles[i]),flip,false,flip >= 1)
			continue
		Art.face(canvas,rect,int(event.tiles[i]))
