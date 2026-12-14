extends Node2D

const Art = preload("res://ui/art.gd")
const Felt = preload("res://ui/table_felt.gd")
const Effects = preload("res://ui/table_effects.gd")
const Ink = preload("res://ui/ink.gd")
const Layout = preload("res://ui/table_layout.gd")
const Phone = preload("res://ui/phone.gd")
const Tiles = preload("res://game/tiles.gd")
const Round = preload("res://game/round.gd")
var game: Round
var winner_title: String
var font: Font
var brush: Font
var age := 0.0
var backdrop := Node2D.new()
var felt := Felt.new()
var glow := GradientTexture2D.new()

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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
	backdrop.draw_rect(Phone.screen,Color(0.01,0.05,0.04,0.55))

func draw_background(canvas: Node2D) -> void:
	Felt.surround(canvas)
	Felt.masthead(canvas,brush)
	felt.surface(canvas)
	canvas.draw_circle(Felt.CENTER,72,Ink.SHADE,true,-1,true)
	canvas.draw_texture_rect(Felt.COMPASS,Rect2(Felt.CENTER-Vector2(74,74),Vector2(148,148)),false)
	Effects.lettering(canvas,"win",Felt.CENTER,82,1.0)
	Art.label(canvas,font,Vector2(600 if Phone.active else 1090,54),"%s风圈　·　第 %02d 局" % [Tiles.WINDS[game.round_wind()],game.number],25 if Phone.active else 19,Art.GOLD)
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
