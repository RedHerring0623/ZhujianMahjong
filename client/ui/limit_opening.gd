extends "res://ui/win_opening.gd"

const FILMS := {
	"大四喜":preload("res://assets/settlement/limit/winds.ogv"),
	"大三元":preload("res://assets/settlement/limit/dragons.ogv"),
	"绿一色":preload("res://assets/settlement/limit/bamboo.ogv"),
	"九莲宝灯":preload("res://assets/settlement/limit/lotus.ogv"),
	"四杠":preload("res://assets/settlement/limit/pillars.ogv"),
	"连七对":preload("res://assets/settlement/limit/koi.ogv"),
	"十三幺":preload("res://assets/settlement/limit/orphans.ogv"),
}
const SKY := preload("res://assets/settlement/limit/sky.webp")
const FLIGHT := 1.30
const FILM_AT := 2.66
const FILM_TIME := 4.25
const SCREEN := Rect2(0,0,1440,900)
const FOCUS := Vector2(720,459)

var patterns := PackedStringArray()
var player := VideoStreamPlayer.new()
var sound := AudioStreamPlayer.new()
var film_index := -1
var groups := []
var hand_width := 0.0

func end_time() -> float:
	return FILM_AT + FILM_TIME * patterns.size()

func _ready() -> void:
	super()
	var hand: Array = game.hands[game.winner].duplicate()
	hand.erase(game.winning_tile)
	if not hand.is_empty():
		groups.append(hand)
	for meld in game.melds[game.winner]:
		groups.append(meld.tiles)
	groups.append([game.winning_tile])
	for group in groups:
		hand_width += 60 * group.size()
	hand_width += 14 * (groups.size()-1)
	player.expand = true
	player.size = SCREEN.size
	player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	player.show_behind_parent = true
	player.hide()
	add_child(player)
	add_child(sound)
	sound.stream = preload("res://assets/settlement/limit/ascent.wav")
	sound.play()
	visibility_changed.connect(_sync_video)
	seek(0.0)

func _sync_video() -> void:
	player.paused = not is_visible_in_tree()
	sound.stream_paused = player.paused

func seek(seconds: float) -> void:
	age = seconds
	if age >= end_time():
		sound.stop()
		player.stop()
		player.stream = null
		hide()
		return
	if age >= FILM_AT:
		var index := floori((age-FILM_AT)/FILM_TIME)
		if index != film_index:
			film_index = index
			player.stream = FILMS[patterns[index]]
			player.show()
			player.play()
			_sync_video()
		backdrop.hide()
	else:
		backdrop.position.y = 1500 * smoothstep(FLIGHT, FILM_AT, age)
	modulate.a = 1 - smoothstep(end_time()-0.24,end_time(),age)
	queue_redraw()

func _draw() -> void:
	if age < FILM_AT:
		_draw_ascent()
		return
	var t := age - FILM_AT - FILM_TIME*film_index
	var reveal := smoothstep(0.35,1.18,t)
	var color := Color("#ffebbb",reveal)
	var title_y := lerpf(660,619,reveal)
	# Keep the entire upper field available for the moving subject.
	draw_polygon(PackedVector2Array([Vector2(0,400),Vector2(1440,400),Vector2(1440,900),Vector2(0,900)]),
		PackedColorArray([Color.TRANSPARENT,Color.TRANSPARENT,Color("#031815f4"),Color("#031815f4")]))
	var title_baseline := title_y-30 + (brush.get_ascent(88)-brush.get_descent(88))*0.5
	draw_string_outline(brush,Vector2(0,title_baseline+2),patterns[film_index],HORIZONTAL_ALIGNMENT_CENTER,1440,88,7,Color(0.08,0.07,0.05,reveal*0.92))
	Art.centered(self,brush,Rect2(0,title_y-85,1440,110),patterns[film_index],88,color)
	Art.centered(self,font,Rect2(0,title_y+29,1440,35),"%s　·　88 番" % winner_title,23,color)
	if film_index == patterns.size()-1:
		_draw_hand(t)
	draw_rect(SCREEN,Color(1,0.91,0.66,0.90*(1-smoothstep(0,0.32,t))))

func _draw_backdrop() -> void:
	backdrop.draw_rect(Rect2(0,-1600,1440,1600),Color("#091a19"))
	super()

func _draw_ascent() -> void:
	var zoom := smoothstep(0,0.65,age)
	var charge := smoothstep(0.59,FLIGHT,age)
	var rise := clampf((age-FLIGHT)/(FILM_AT-FLIGHT),0,1)
	var camera := smoothstep(0,0.90,rise)
	if rise > 0:
		var sky_y := lerpf(-210,-5,camera)
		draw_texture_rect(SKY,Rect2(-100,sky_y,1640,1120),false,Color(1,1,1,smoothstep(0,0.48,rise)))
	draw_rect(SCREEN,Color(0.015,0.035,0.033,0.36*zoom*(1-camera)))
	var source := Vector2(720 + (game.hands[game.winner].size()-1)*31.5 + 42,765)
	if game.turn != game.winner:
		var seat := posmod(game.turn-game.winner,4)
		var n: int = game.rivers[game.turn].size()
		source = Layout.river_slot(seat,maxi(n-1,0),maxi(n,1)).get_center()
	var jitter := Vector2(sin(age*105)*5,cos(age*86)*3)*charge
	var pos := source.lerp(FOCUS,zoom)+jitter+backdrop.position
	if pos.y < 1080:
		draw_set_transform(pos,charge*0.034*sin(age*89),Vector2.ONE*lerpf(0.36,1.38,zoom))
		draw_texture_rect(glow,Rect2(-192,-194,384,388),false,Color(1,1,1,charge))
		var rect := Rect2(-76,-107,152,214)
		Art.face(self,rect,game.winning_tile,true)
		if game.winning_tile == game.wildcard:
			Art.wildcard_corner(self,font,rect)
		draw_set_transform(Vector2.ZERO)
	if rise <= 0:
		return
	var head := Vector2(720+sin(rise*PI)*90,lerpf(459,95,sin(rise*PI/2)))
	var trail := pos-head
	for i in range(5):
		var width := (5-i)*7.0
		var end := head+trail*minf(1.0,rise*4.2)
		draw_colored_polygon(PackedVector2Array([head-Vector2(width*0.35,0),end-Vector2(width,0),
			end+Vector2(width,0),head+Vector2(width*0.35,0)]),Color(1,0.73+0.05*i,0.34+0.12*i,0.12+i*0.09))
	draw_texture_rect(glow,Rect2(head-Vector2(90,90),Vector2(180,180)),false)
	draw_circle(head,7,Color("#fff9dc"),true,-1,true)
	for i in range(32):
		var fraction := fposmod(i*0.618 + rise*1.5,1)
		var spark := head + trail* fraction
		spark.x += sin(i*2.4+rise*6)*(12+fraction*90)
		draw_line(spark,spark+Vector2(-2,10+fraction*18),Color(1,0.85,0.54,0.62*(1-fraction)),2,true)
	draw_rect(SCREEN,Color(1,0.91,0.66,smoothstep(0.85,1,rise)*0.94))

func _draw_hand(t: float) -> void:
	var x := (1440-hand_width)*0.5
	var slot := 0
	for j in range(groups.size()):
		for face: int in groups[j]:
			var enter := smoothstep(1.62+slot*0.035,2.03+slot*0.035,t)
			if enter > 0:
				var win := j == groups.size()-1
				var rect := Rect2(x,713+(1-enter)*72-(8 if win else 0),56,79)
				if win:
					draw_texture_rect(glow,rect.grow(30),false)
				Art.face(self,rect,face,win)
				if face == game.wildcard:
					Art.wildcard_corner(self,font,rect)
			x += 60
			slot += 1
		x += 14
