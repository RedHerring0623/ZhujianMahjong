extends RefCounted

const Art = preload("res://ui/art.gd")
const Tiles = preload("res://game/tiles.gd")
const FELT := Color("#17483e")
const CREAM := Color("#f0ebd9")
var table_light := GradientTexture2D.new()

func _init() -> void:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(0.35,0.56,0.43,0.25), Color(0.35,0.56,0.43,0)])
	table_light.gradient = gradient
	table_light.fill = GradientTexture2D.FILL_RADIAL
	table_light.fill_from = Vector2(0.5,0.46)
	table_light.fill_to = Vector2(1.0,0.46)

func paint(canvas: CanvasItem, font: Font, wall: int, dealer: int, turn: int) -> void:
	Art.box(canvas, Rect2(36, 88, 1368, 576), Color("#233c33"), 26, Color("#64745a"))
	Art.box(canvas, Rect2(43, 95, 1354, 562), FELT, 22, Color("#77917a"))
	Art.box(canvas, Rect2(53, 105, 1334, 542), FELT, 18, Color("#386357"))
	canvas.draw_texture_rect(table_light, Rect2(60,110,1320,530), false)
	_draw_bamboo(canvas, Vector2(88,238), 1)
	_draw_bamboo(canvas, Vector2(1352,513), -1)
	for point in [Vector2(77,128), Vector2(1363,128), Vector2(77,625), Vector2(1363,625)]:
		canvas.draw_circle(point, 2.5, Art.GOLD, true, -1, true)
	_draw_compass(canvas,font,wall,dealer,turn)

func _draw_bamboo(canvas: CanvasItem, origin: Vector2, direction: int) -> void:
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
	var center := Vector2(720, 374)
	canvas.draw_circle(center, 75, Color("#19463b"), true, -1, true)
	canvas.draw_arc(center, 75, 0, TAU, 120, Color("#78917a"), 1.4, true)
	canvas.draw_arc(center, 68, 0, TAU, 120, Color("#476e5d"), 1, true)
	for i in range(48):
		var v := Vector2.RIGHT.rotated(i * TAU / 48)
		canvas.draw_line(center + v * 69, center + v * (74 if i % 4 == 0 else 71), Color("#80957b"), 1, true)
	Art.centered(canvas, font, Rect2(675, 326, 90, 65), str(wall), 47, CREAM)
	Art.centered(canvas, font, Rect2(665, 386, 110, 31), "牌墙余张", 15, Art.GOLD)
	var offsets := [Vector2(0, 88), Vector2(89, 0), Vector2(0, -88), Vector2(-89, 0)]
	for seat in range(4):
		var p: Vector2 = center + offsets[seat]
		if seat == turn:
			canvas.draw_circle(p, 13, Art.GOLD, true, -1, true)
		Art.centered(canvas, font, Rect2(p - Vector2(14,14), Vector2(28,28)), Tiles.WINDS[posmod(seat-dealer,4)], 16, FELT if seat == turn else Art.DIM)
