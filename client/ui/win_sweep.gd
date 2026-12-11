extends "res://ui/win_opening.gd"

const SWEEP = preload("res://assets/settlement/sweep.webp")
const TITLES = preload("res://assets/settlement/titles.webp")
const DURATION := 1.65

var sweep := Sprite2D.new()

func _ready() -> void:
	super()
	add_child(sweep)
	sweep.show_behind_parent = true
	sweep.texture = SWEEP
	sweep.centered = false
	sweep.region_enabled = true
	sweep.position = Vector2(-22, 125)
	sweep.scale = Vector2(1490, 530) / SWEEP.get_size()
	seek(0.0)

func seek(seconds: float) -> void:
	age = seconds
	visible = age < DURATION
	if visible:
		var wipe := smoothstep(0.0,0.37,age)
		sweep.region_rect = Rect2(Vector2.ZERO, SWEEP.get_size() * Vector2(wipe,1))
		modulate.a = 1.0 - smoothstep(1.32,DURATION,age)
		queue_redraw()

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
