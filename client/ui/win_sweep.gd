extends Node2D

const Art = preload("res://ui/art.gd")
const Layout = preload("res://ui/table_layout.gd")
const Tiles = preload("res://game/tiles.gd")
const Round = preload("res://game/round.gd")
const SWEEP = preload("res://assets/settlement/sweep.webp")
const TITLES = preload("res://assets/settlement/titles.webp")
const DURATION := 1.65

var game: Round
var winner_title: String
var font: Font
var brush: Font
var age := 0.0
var backdrop := Node2D.new()
var sweep := Sprite2D.new()
var glow := GradientTexture2D.new()

func _ready() -> void:
	add_child(backdrop)
	backdrop.show_behind_parent = true
	backdrop.draw.connect(_draw_backdrop)
	add_child(sweep)
	sweep.show_behind_parent = true
	sweep.texture = SWEEP
	sweep.centered = false
	sweep.region_enabled = true
	sweep.position = Vector2(-22, 125)
	sweep.scale = Vector2(1490, 530) / SWEEP.get_size()
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(1,0.80,0.39,0.85), Color(1,0.66,0.22,0)])
	glow.gradient = gradient
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5,0.5)
	glow.fill_to = Vector2(1,0.5)
	seek(0.0)

func seek(seconds: float) -> void:
	age = seconds
	visible = age < DURATION
	if visible:
		var wipe := smoothstep(0.0,0.37,age)
		sweep.region_rect = Rect2(Vector2.ZERO, SWEEP.get_size() * Vector2(wipe,1))
		modulate.a = 1.0 - smoothstep(1.32,DURATION,age)
		queue_redraw()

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

func _draw() -> void:
	var enter := smoothstep(0.04,0.37,age)
	var land := smoothstep(1.12,1.62,age)
	var cell := 0 if game.turn == game.winner else (2 if game.rob_kong else 1)
	var side := TITLES.get_width() / 3.0
	var ink := Color("#fff0cb",enter)
	var lettering := Rect2(128 - 100*(1-enter),104,530,505)
	draw_texture_rect_region(TITLES,lettering,Rect2(cell*side,0,side,TITLES.get_height()),Color(1,1,1,enter))
	Art.label(self,font,Vector2(182,518),winner_title + "　·　" + Tiles.title(game.winning_tile),25,ink)
	Art.box(self,Rect2(145,490,29,34),Color("#a53b2e",enter),3)
	Art.centered(self,brush,Rect2(145,490,29,34),"和",24,ink)
	var pos := Vector2(1102 + (1-enter)*185,379 - sin(enter*PI)*25).lerp(Vector2(1214,260),land)
	var scale_factor := lerpf(1.0,48.0/146,land)
	draw_set_transform(pos, lerpf(0.18 + (1-enter)*0.32,0.0,land), Vector2.ONE*scale_factor)
	draw_texture_rect(glow,Rect2(-235,-229,470,458),false, Color(1,1,1,enter))
	var face := Rect2(-73,-103.5,146,207)
	Art.face(self,face,game.winning_tile,true)
	if game.winning_tile == game.wildcard:
		Art.wildcard_corner(self,font,face)
	draw_set_transform(Vector2.ZERO)
