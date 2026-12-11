extends Node2D

const Art = preload("res://ui/art.gd")
const Layout = preload("res://ui/table_layout.gd")
const Tiles = preload("res://game/tiles.gd")
const Round = preload("res://game/round.gd")
var game: Round
var winner_title: String
var font: Font
var brush: Font
var age := 0.0
var backdrop := Node2D.new()
var glow := GradientTexture2D.new()

func _ready() -> void:
	add_child(backdrop)
	backdrop.show_behind_parent = true
	backdrop.draw.connect(_draw_backdrop)
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(1,0.80,0.39,0.85), Color(1,0.66,0.22,0)])
	glow.gradient = gradient
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5,0.5)
	glow.fill_to = Vector2(1,0.5)

func _draw_backdrop() -> void:
	draw_background(backdrop)
	var hand: Array = game.hands[game.winner].duplicate()
	hand.erase(game.winning_tile)
	var x := (1440.0 - hand.size() * 63) * 0.5
	for face: int in hand:
		Art.face(backdrop, Rect2(x,723,59,83), face)
		x += 63
	backdrop.draw_rect(Rect2(0,0,1440,900), Color(0.01,0.05,0.04,0.55))

func draw_background(canvas: Node2D) -> void:
	canvas.draw_rect(Rect2(0,0,1440,900), Color("#0c211d"))
	Art.box(canvas, Rect2(40,88,1360,574), Color("#18443a"), 23, Color("#5b6f51"))
	Art.box(canvas, Rect2(52,100,1336,550), Color("#163f35"), 17, Color("#446854"))
	Art.label(canvas, brush, Vector2(66,60), "竹间麻将", 33, Art.IVORY)
	Art.label(canvas, font, Vector2(1090,54), "%s风圈　·　第 %02d 局" % [Tiles.WINDS[game.round_wind()],game.number], 19, Art.GOLD)
	_draw_table_tiles(canvas)

func _draw_table_tiles(canvas: Node2D) -> void:
	for seat in range(4):
		var river: Array = game.rivers[seat]
		for i in range(river.size()):
			Art.face(canvas,Layout.river_slot(posmod(seat-game.winner,4),i,river.size()),int(river[i]))
	var groups: Array = game.melds[game.winner]
	var x := 720.0
	for meld in groups:
		x -= meld.tiles.size() * 18.5 + 5
	for meld in groups:
		for face: int in meld.tiles:
			Art.face(canvas, Rect2(x,155,35,49),face)
			x += 37
		x += 10

func seek(seconds: float) -> void:
	age = seconds
