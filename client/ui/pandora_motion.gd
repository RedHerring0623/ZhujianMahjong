extends RefCounted

const Layout = preload("res://ui/table_layout.gd")
const Art = preload("res://ui/art.gd")
const Cards = preload("res://game/augments.gd")
const Tiles = preload("res://game/tiles.gd")

# The rules emit occupied tiles in slot order, omitting empty slots. Use the
# event's bench snapshot, not the current hand or a search for equal faces.
static func changes(bench: Array, before: Array, after: Array) -> Dictionary:
	var flips := {}
	if before.size() != after.size():
		return flips
	var index := 0
	for slot in range(bench.size()):
		var face := int(bench[slot])
		if face < 0:
			continue
		if index >= after.size() or face != int(after[index]):
			return {}
		if face != int(before[index]):
			flips[slot] = Vector2i(int(before[index]),face)
		index += 1
	return flips if index == after.size() else {}

static func turn(slot: int, t: float) -> float:
	# Read the old face first. Stagger by physical slot so both results can be followed.
	return smoothstep(0.20 + slot * 0.065, 0.62 + slot * 0.065, t)

static func paint(canvas: CanvasItem, font: Font, flips: Dictionary, wildcard: int, t: float) -> void:
	if flips.is_empty():
		return
	var card: Dictionary = Cards.CARDS[Cards.Id.PANDORA]
	var ink: Color = card.color
	var strength := (0.5 + 0.5 * smoothstep(0,0.12,t)) * (1 - smoothstep(0.78,1,t))
	var caption := PackedStringArray()
	for slot: int in flips:
		var pair: Vector2i = flips[slot]
		var u := turn(slot,t)
		var face := pair.x if u < 0.5 else pair.y
		var bounds := Layout.bench_slot(slot)
		var tile := Layout.BENCH_FACE
		tile.position += bounds.position
		# Keep the rim outside the face and draw an edge-on silhouette at mid-turn.
		Art.box(canvas,bounds.grow(2),Color("#14332e"),7,Color(ink,0.22 + 0.72 * strength))
		var pivot := tile.get_center()
		var stretch := maxf(0.055,absf(cos(PI*u)))
		canvas.draw_set_transform(pivot,0,Vector2(stretch,1))
		var local := Rect2(-tile.size * 0.5,tile.size)
		Art.face(canvas,local,face)
		if face == wildcard and stretch > 0.32:
			Art.wildcard_corner(canvas,font,local)
		canvas.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
		var beat := sin(PI*u)
		if beat > 0.01:
			canvas.draw_line(pivot-Vector2(0,33),pivot+Vector2(0,33),Color(ink,pow(beat,8)),2,true)
		var text := Tiles.title(pair.x)
		if u >= 0.5:
			text += " → " + Tiles.title(pair.y)
		caption.append(text)

	var anchor := Layout.bench_slot(0).position
	var origin := Vector2(anchor.x,anchor.y-31)
	var details := "    ".join(caption)
	var width := 174.0 + font.get_string_size(details,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
	Art.box(canvas,Rect2(origin,Vector2(width,26)),Color("#153c35"),6,Color(ink,0.32 + strength*0.48))
	Art.leaf(canvas,origin+Vector2(8,20),Vector2(13,-14),ink)
	Art.label(canvas,font,origin+Vector2(28,19),card.title,16,ink.lerp(Color.WHITE,strength*0.45))
	Art.label(canvas,font,origin+Vector2(156,19),details,16,Art.IVORY)
