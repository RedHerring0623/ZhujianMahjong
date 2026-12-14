extends "res://ui/win_opening.gd"

const SWEEP = preload("res://assets/settlement/sweep.webp")
const TITLES = preload("res://assets/settlement/titles.webp")
const DURATION := 1.65

var sweep := Sprite2D.new()
var sound := AudioStreamPlayer.new()
var paint := ShaderMaterial.new()

func _ready() -> void:
	super()
	add_child(sweep)
	sweep.show_behind_parent = true
	sweep.texture = SWEEP
	sweep.centered = false
	paint.shader = preload("res://ui/win_ink.gdshader")
	sweep.material = paint
	sweep.position = Vector2(-22, 125)
	sweep.scale = Vector2(1490, 530) / SWEEP.get_size()
	add_child(sound)
	sound.stream = preload("res://assets/audio/win.wav")
	sound.volume_db = -5
	if DisplayServer.get_name() != "headless":
		sound.play()
	visibility_changed.connect(func(): sound.stream_paused = not is_visible_in_tree())
	seek(0.0)

func seek(seconds: float) -> void:
	age = seconds
	visible = age < DURATION
	if not visible:
		sound.stop()
		return
	var wipe := smoothstep(0.0,0.37,age)
	paint.set_shader_parameter("written",wipe)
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
	var credit := winner_title + "　·　" + Tiles.title(game.winning_tile)
	var width := font.get_string_size(credit,HORIZONTAL_ALIGNMENT_LEFT,-1,25).x
	Ink.stroke(self,Rect2(98,473,width+172,68),Color(1,1,1,enter))
	Art.label(self,font,Vector2(187,516),credit,25,ink)
	Art.box(self,Rect2(145,490,29,34),Color("#a53b2e",enter),3)
	Art.centered(self,brush,Rect2(145,490,29,34),"和",24,ink)
	var pos := Vector2(1102 + (1-enter)*185,379 - sin(enter*PI)*25).lerp(Vector2(1214,260),land)
	# Light spills off the edge as the physical tile turns toward the viewer.
	var reveal := smoothstep(0.025,0.405,age)
	var spread := smoothstep(0.21,1.3,age)
	var radius := 128 + 37*spread
	var opacity := enter*(1.0-land)
	for i in range(3):
		var angle := age*(0.64 if i != 1 else -0.37)+i*2.1
		var r := radius + 6*i
		draw_arc(pos,r,angle,angle+1.81,56,Color(Ink.GOLD,opacity*0.84),1.45,true)
		Ink.diamond(self,pos+Vector2.from_angle(angle)*r,4,Color(Ink.PAPER,opacity))
	for i in range(49):
		var angle := i*2.4 + age*0.30
		var dist := 78+spread*(116+59*cos(17*i))
		var fleck := pos+Vector2.from_angle(angle)*dist
		var power := opacity*(0.65+0.35*sin(i*4+age*7))
		Effects.glow(self,fleck,11,Color(Effects.GOLD,power*0.74))
		Ink.diamond(self,fleck,2.7+1.4*sin(13*i),Color(Ink.PAPER,power))
	var scale_factor := lerpf(1.0,48.0/146,land) * (0.72+0.28*enter)
	draw_set_transform(pos, lerpf(0.18 + (1-enter)*0.32,0.0,land), Vector2.ONE*scale_factor)
	draw_texture_rect(glow,Rect2(-235,-229,470,458),false, Color(1,1,1,enter))
	var face := Rect2(-73,-103.5,146,207)
	Art.turn_tile(self,face,game.winning_tile,reveal,true)
	if reveal >= 0.95 and game.winning_tile == game.wildcard:
		Art.wildcard_corner(self,font,face)
	draw_set_transform(Vector2.ZERO)
