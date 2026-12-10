extends RefCounted

const Layout = preload("res://ui/table_layout.gd")
const FACES: Texture2D = preload("res://assets/tiles/hongkong.png")
const CELL_SIZE := Vector2(160, 224)
const IVORY := Color("#f0e6cd")
const GOLD := Color("#d7b978")
const DIM := Color("#9eb5a8")
const LINE := Color("#396058")
const RED := Color("#ae4535")
static var lock_style: StyleBoxFlat

static func box(canvas: CanvasItem, rect: Rect2, color: Color, radius := 8, border := Color.TRANSPARENT) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	if border.a > 0:
		style.set_border_width_all(1)
		style.border_color = border
	canvas.draw_style_box(style, rect)

static func label(canvas: CanvasItem, font: Font, at: Vector2, value: String, size: int, color: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	canvas.draw_string(font, at, value, align, width, size, color)

static func centered(canvas: CanvasItem, font: Font, bounds: Rect2, value: String, fontsize: int, color: Color) -> void:
	var base := bounds.get_center().y + (font.get_ascent(fontsize) - font.get_descent(fontsize)) * 0.5
	label(canvas, font, Vector2(bounds.position.x, base), value, fontsize, color, bounds.size.x, HORIZONTAL_ALIGNMENT_CENTER)

static func face(canvas: CanvasItem, rect: Rect2, tile: int, raised := false) -> void:
	var h := rect.size.y
	var depth := maxf(2, h * 0.055)
	var r := maxi(2, roundi(h * 0.075))
	box(canvas, Rect2(rect.position + Vector2(0, depth + 2), rect.size), Color("#102e28"), r)
	box(canvas, Rect2(rect.position + Vector2(0, depth), rect.size), Color("#b8a987"), r)
	box(canvas, rect, Color("#fff5de") if raised else IVORY, r, Color("#fff6e0"))
	# The atlas is indexed by game tile ID, including the eight flowers.
	var region := Rect2(Vector2(tile % 9, tile / 9) * CELL_SIZE, CELL_SIZE)
	var scale_factor := minf(rect.size.x / CELL_SIZE.x, rect.size.y / CELL_SIZE.y)
	var size := CELL_SIZE * scale_factor
	canvas.draw_texture_rect_region(FACES, Rect2(rect.get_center() - size / 2, size), region)

static func leaf(canvas: CanvasItem, base: Vector2, direction: Vector2, color: Color) -> void:
	var normal := direction.orthogonal() * 0.14
	canvas.draw_colored_polygon(PackedVector2Array([base, base + direction * 0.44 + normal, base + direction, base + direction * 0.51 - normal]), color)

static func wildcard_corner(canvas: CanvasItem, font: Font, rect: Rect2) -> void:
	var leg := rect.size.x * 0.55
	var corner := Vector2(rect.end.x - 2, rect.position.y + 2)
	canvas.draw_colored_polygon(PackedVector2Array([corner - Vector2(leg, 0), corner, corner + Vector2(0, leg)]), Color("#bd302d"))
	var caption_size := leg * 0.50
	var middle := corner + Vector2(-leg, leg) * 0.29
	centered(canvas, font, Rect2(middle - Vector2.ONE * caption_size / 2, Vector2.ONE * caption_size), "癞", maxi(8, roundi(leg * 0.44)), Color.WHITE)

static func lock_badge(canvas: CanvasItem, font: Font, rect: Rect2) -> void:
	if lock_style == null:
		lock_style = StyleBoxFlat.new()
		lock_style.bg_color = Color("#314440")
		lock_style.set_corner_radius_all(4)
	var scale_factor := minf(rect.size.x / Layout.HAND_FACE.x, rect.size.y / Layout.HAND_FACE.y)
	var side := 22.0 * scale_factor
	var inset := 2.0 * scale_factor
	var badge := Rect2(rect.position.x + inset, rect.end.y - side - inset, side, side)
	canvas.draw_style_box(lock_style, badge)
	centered(canvas, font, badge, "锁", maxi(1, roundi(15 * scale_factor)), GOLD)

static func back(canvas: CanvasItem, rect: Rect2) -> void:
	box(canvas, rect, Color("#9f9c77"), 3)
	box(canvas, Rect2(rect.position, rect.size - Vector2(0, 3)), Color("#6b9b86"), 3, Color("#98b6a0"))
	canvas.draw_line(rect.position + Vector2(3, 4), rect.end - Vector2(3, 7), Color("#82aa93"), 1, true)

static func public_face(canvas: CanvasItem, rect: Rect2, tile: int, hovered: int) -> void:
	face(canvas, rect, tile)
	if tile == hovered:
		canvas.draw_rect(rect, Color(1.0, 0.69, 0.10, 0.27))
		canvas.draw_rect(rect.grow(-1), Color("#ffc34d"), false, 2.4, true)

static func meld_back(index: int, count: int, concealed: bool) -> bool:
	return concealed and (index == 0 or index == count - 1)

static func meld_faces(canvas: CanvasItem, pos: Vector2, size: Vector2, tiles: Array, concealed := false, hovered := -1) -> void:
	for index in range(tiles.size()):
		var rect := Rect2(pos + Vector2(index * (size.x + 1), 0), size)
		if meld_back(index,tiles.size(),concealed):
			back(canvas, rect)
		else:
			public_face(canvas, rect, tiles[index], hovered)

static func claim_tiles(option: Dictionary, offered: int) -> Array:
	if option.kind == "win":
		return []
	if option.kind == "chow":
		return [option.first, option.first + 1, option.first + 2]
	var tile: int = option.get("tile", offered)
	return [tile, tile, tile] if option.kind == "pung" else [tile, tile, tile, tile]

static func add_claim_preview(button: Button, faces: Array) -> void:
	if faces.is_empty():
		return
	var face_width := faces.size() * 26
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var preview := Node2D.new()
	button.add_child(preview)
	preview.position = Vector2(button.size.x - face_width - 8, 5)
	button.resized.connect(func(): preview.position.x = button.size.x - face_width - 8)
	preview.draw.connect(func(): meld_faces(preview, Vector2.ZERO, Vector2(25,35), faces))
