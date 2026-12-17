extends RefCounted

const Layout = preload("res://ui/table_layout.gd")
const Phone = preload("res://ui/phone.gd")
const FACES: Texture2D = preload("res://assets/tiles/hongkong.png")
const CELL_SIZE := Vector2(160, 224)
const BODY: Texture2D = preload("res://assets/tiles/jade.png")
const FRAME := Vector2(256,320)
const LAST := 34
const PITCH := deg_to_rad(13.0)
const IVORY := Color("#f0e6cd")
const GOLD := Color("#d7b978")
const DIM := Color("#9eb5a8")
const LINE := Color("#396058")
const RED := Color("#ae4535")
# Fall back to character boundaries for words wider than the column.
const WRAP := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
static var _number_gap := RegEx.create_from_string(r"(?<=[0-9]) (?=\p{Han})")
static var lock_style: StyleBoxFlat
static var shadow: StyleBoxFlat

# Keep quantities like "10 番" together without changing the catalog text.
static func keep_units(value: String) -> String:
	return _number_gap.sub(value,"\u00a0",true)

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

static func _contact(canvas: CanvasItem, rect: Rect2, raised: bool) -> void:
	if shadow == null:
		shadow = StyleBoxFlat.new()
		shadow.bg_color = Color("#001011b0")
		shadow.shadow_color = Color("#00080b94")
		shadow.shadow_size = 4
		shadow.set_corner_radius_all(6)
	var offset := Vector2(0.8,rect.size.y*(0.15 if raised else 0.087))
	canvas.draw_style_box(shadow,Rect2(rect.position+offset,rect.size).grow(-0.7))

# Orthographic projection of the 2 x 2.8 x 1 body in artwork/tiles.py. The image
# contains no tile IDs. Only the visible, viewer-specific face gets a decal.
static func turn_tile(canvas: CanvasItem, rect: Rect2, tile: int, flip: float, raised := false, grounded := false) -> void:
	var frame := clampi(roundi(flip*LAST),0,LAST)
	if grounded:
		_contact(canvas,rect,raised)
	var pixel := rect.size / Vector2(200,280*cos(PITCH))
	var center := rect.get_center() + Vector2(0,50*sin(PITCH)*pixel.y)
	var body := Rect2(center-FRAME*pixel/2,FRAME*pixel)
	var src := Rect2(Vector2(frame%7,frame/7)*FRAME,FRAME)
	var tint := Color(1.12,1.12,1.09) if raised else Color(1.045,1.025,1.0)
	canvas.draw_texture_rect_region(BODY,body,src,tint)
	if frame <= LAST/2 or tile < 0:
		return
	var uv := Vector2(tile%9,tile/9)*CELL_SIZE
	var size := CELL_SIZE*minf(rect.size.x/CELL_SIZE.x,rect.size.y/CELL_SIZE.y)
	if frame == LAST:
		canvas.draw_texture_rect_region(FACES,Rect2(rect.get_center()-size/2,size),Rect2(uv,CELL_SIZE))
		return
	var angle := PI*(1.0-float(frame)/LAST)
	var origin := center + Vector2(50*sin(angle),-50*cos(angle)*sin(PITCH))*pixel
	var x := Vector2(size.x*cos(angle),size.x*pixel.y/pixel.x*sin(angle)*sin(PITCH))/2
	var y := Vector2(0,size.y/2)
	var vertices := PackedVector2Array([origin-x-y,origin+x-y,origin+x+y,origin-x+y])
	var start := uv/FACES.get_size()
	var end := (uv+CELL_SIZE)/FACES.get_size()
	var uvs := PackedVector2Array([start,Vector2(end.x,start.y),end,Vector2(start.x,end.y)])
	canvas.draw_polygon(vertices,PackedColorArray([Color.WHITE]),uvs,FACES)

static func face(canvas: CanvasItem, rect: Rect2, tile: int, raised := false) -> void:
	turn_tile(canvas,rect,tile,1,raised,true)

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
	turn_tile(canvas,rect,-1,0,false,true)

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
	if option.kind in ["win","pass_lock"]:
		return []
	if option.kind == "chow":
		return [option.first, option.first + 1, option.first + 2]
	var tile: int = option.get("tile", offered)
	return [tile, tile, tile] if option.kind == "pung" else [tile, tile, tile, tile]

static func add_claim_preview(button: Button, faces: Array) -> void:
	if faces.is_empty():
		return
	var size := Vector2(34,47) if Phone.active else Vector2(25,35)
	var face_width := faces.size() * (size.x+1)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var preview := Node2D.new()
	button.add_child(preview)
	var align_preview := func():
		preview.position = Vector2(button.size.x-face_width-8,(button.size.y-size.y)/2-1 if Phone.active else 5)
	button.resized.connect(align_preview)
	align_preview.call()
	preview.draw.connect(func(): meld_faces(preview,Vector2.ZERO,size,faces))

static func phone_actions(parent: Control) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.name = "Actions"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = FlowContainer.ALIGNMENT_END
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	row.add_theme_constant_override("h_separation",13)
	row.add_theme_constant_override("v_separation",10)
	parent.add_child(row)
	row.position = Vector2(360-Phone.extra,716)
	row.size = Vector2(1044+Phone.extra*2,0)
	return row

static func phone_action(b: Button, font: Font, faces: Array = []) -> void:
	b.add_theme_font_override("font",font)
	b.add_theme_font_size_override("font_size",27)
	var width := font.get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,27).x
	b.custom_minimum_size = Vector2(maxf(116,width+45+faces.size()*35),77)
	# Moving a tile to the bench can rebuild actions within a single input frame.
	# Set the touch target immediately, before the flow container's deferred sort.
	b.reset_size()
	add_claim_preview(b,faces)
