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
const LAND := 0.43
const BEAM := 1.20
const LIFT := 1.62
const FILM_AT := 2.66
const FILM_TIME := 4.25
const SCREEN := Rect2(0,0,1440,900)
var viewer_seat := 0
var landing_slot: Rect2
var throw_from: Vector2
var landing_index := -1

var patterns := PackedStringArray()
var player := VideoStreamPlayer.new()
var sound := AudioStreamPlayer.new()
var film_index := -1
var groups := []
var hand_width := 0.0

func end_time() -> float:
	return FILM_AT + FILM_TIME * patterns.size()

func _ready() -> void:
	var river: Array = game.rivers[game.turn]
	landing_index = river.size() if game.winning_river_index < 0 else clampi(game.winning_river_index,0,river.size())
	var seat := posmod(game.turn-viewer_seat,4)
	landing_slot = Layout.river_slot(seat,landing_index,river.size()+1)
	if seat == 0:
		var count: int = game.hands[game.winner].size()
		throw_from = Layout.hand_slot(count-1,count,1).get_center() if game.turn == game.winner else Vector2(967,765)
	else:
		throw_from = Layout.seat_pos(seat)+Vector2(0,29)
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
	if Phone.active:
		# Keep the film at its original aspect ratio and cover the score below it.
		var surround := ColorRect.new()
		surround.position = Phone.screen.position
		surround.size = Phone.screen.size
		surround.color = Ink.SHADE
		surround.mouse_filter = Control.MOUSE_FILTER_IGNORE
		surround.show_behind_parent = true
		add_child(surround)
		move_child(surround,0)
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
		backdrop.position.y = 1050 * smoothstep(LIFT, FILM_AT, age)
	modulate.a = 1 - smoothstep(end_time()-0.24,end_time(),age)
	queue_redraw()

func _draw() -> void:
	if age < FILM_AT:
		_draw_ascent()
		return
	var t := age - FILM_AT - FILM_TIME*film_index
	var reveal := smoothstep(0.70,1.35,t)
	var color := Color("#ffebbb",reveal)
	var title_y := lerpf(665,626,reveal)
	# Keep the entire upper field available for the moving subject.
	draw_polygon(PackedVector2Array([Vector2(0,400),Vector2(1440,400),Vector2(1440,900),Vector2(0,900)]),
		PackedColorArray([Color("#03171c00"),Color("#03171c00"),Color("#03171cf4"),Color("#03171cf4")]))
	var credit := "%s　·　88 番" % winner_title
	var gap := font.get_string_size(credit,HORIZONTAL_ALIGNMENT_LEFT,-1,23).x*0.5+22
	Ink.rule(self,Vector2(720,title_y+45),maxf(236,gap+65),Color(Ink.GOLD,reveal),gap)
	var title_baseline := title_y-30 + (brush.get_ascent(88)-brush.get_descent(88))*0.5
	draw_string_outline(brush,Vector2(0,title_baseline+2),patterns[film_index],HORIZONTAL_ALIGNMENT_CENTER,1440,88,7,Color(0.08,0.07,0.05,reveal*0.92))
	Art.centered(self,brush,Rect2(0,title_y-85,1440,110),patterns[film_index],88,color)
	Art.centered(self,font,Rect2(0,title_y+29,1440,35),credit,23,color)
	if film_index == patterns.size()-1:
		_draw_hand(t)
	draw_rect(Phone.screen,Color(1,0.91,0.66,0.90*(1-smoothstep(0,0.32,t))))

func _draw_backdrop() -> void:
	backdrop.draw_rect(Rect2(Phone.screen.position.x,-1600,Phone.screen.size.x,1600),Color("#091a19"))
	draw_background(backdrop)
	backdrop.draw_rect(Phone.screen,Color(0.01,0.05,0.04,0.40))

func _draw_table_tiles(canvas: Node2D) -> void:
	for owner in range(4):
		var seat := posmod(owner-viewer_seat,4)
		var river: Array = game.rivers[owner]
		var count := river.size() + int(owner == game.turn)
		for i in range(river.size()):
			var slot := i + int(owner == game.turn and i >= landing_index)
			Art.face(canvas,Layout.river_slot(seat,slot,count),int(river[i]))
	var winner_seat := posmod(game.winner-viewer_seat,4)
	var tiles: Array = game.hands[game.winner].duplicate()
	tiles.erase(game.winning_tile)
	for i in range(tiles.size()):
		var rect := Layout.hand_slot(i,tiles.size()+1,1) if winner_seat == 0 else Layout.revealed_slot(winner_seat,i,tiles.size()+1)
		Art.face(canvas,rect,int(tiles[i]))
	var melds: Array = game.melds[game.winner]
	for i in range(melds.size()):
		var rect := Layout.meld_slot(winner_seat,melds,i)
		Art.meld_faces(canvas,rect.position,rect.size,melds[i].tiles,false,-1)

func tile_position(seconds: float) -> Vector2:
	var anchor := landing_slot.get_center()
	if seconds < LAND and (game.turn == game.winner or game.rob_kong):
		var t := smoothstep(0,LAND,seconds)
		return throw_from.lerp(anchor,t) - Vector2(0,48*sin(PI*t))
	var shake := smoothstep(LAND,0.91,seconds)*(1-smoothstep(BEAM,LIFT,seconds))
	var jitter := Vector2(sin(seconds*91)*3.7,cos(seconds*73)*2.3)*shake
	# The camera rises with the tile. Its projected path stays on the landing column.
	var rise := clampf((seconds-LIFT)/(FILM_AT-LIFT),0,1)
	return anchor + jitter - Vector2(0,(anchor.y+132)*pow(rise,1.6))

func _draw_ascent() -> void:
	var anchor := landing_slot.get_center()
	var charge := smoothstep(LAND,BEAM,age)
	var rise := clampf((age-LIFT)/(FILM_AT-LIFT),0,1)
	if rise > 0:
		var sky_y := lerpf(-210,-5,smoothstep(0,1,rise))
		var sky_width := maxf(1640,2.0*maxf(anchor.x-Phone.screen.position.x,Phone.screen.end.x-anchor.x)+120)
		draw_texture_rect(SKY,Rect2(anchor.x-sky_width*0.5,sky_y,sky_width,1120),false,Color(1,1,1,smoothstep(0,0.62,rise)))
	draw_rect(Phone.screen,Color(0.015,0.035,0.033,0.28*charge*(1-rise)))
	var ground := anchor + backdrop.position
	if age > BEAM:
		_draw_beam(ground,smoothstep(BEAM,LIFT+0.10,age))
	var pos := tile_position(age)
	var landed := smoothstep(0,LAND,age)
	var size_factor := 1.0 + charge*1.2 - rise*0.8
	if age < LAND and (game.turn == game.winner or game.rob_kong):
		size_factor = lerpf(1.55,1.0,landed)
	var wobble := sin(age*91)*0.042*charge*(1-smoothstep(BEAM,LIFT,age))
	draw_set_transform(pos,wobble,Vector2.ONE*size_factor)
	var rect := Rect2(-landing_slot.size/2,landing_slot.size)
	draw_texture_rect(glow,rect.grow(37),false,Color(1,1,1,charge))
	Art.face(self,rect,game.winning_tile,true)
	if game.winning_tile == game.wildcard:
		Art.wildcard_corner(self,font,rect)
	draw_set_transform(Vector2.ZERO)
	draw_rect(Phone.screen,Color(1,0.91,0.66,smoothstep(0.85,1,rise)*0.94))

func _draw_beam(ground: Vector2, power: float) -> void:
	var head := Vector2(ground.x,lerpf(ground.y,-85,power))
	if ground.y-head.y < 0.1:
		return
	for i in range(5):
		var w := (5-i)*4.4
		draw_colored_polygon(PackedVector2Array([head-Vector2(w*0.3,0),ground-Vector2(w,0),
			ground+Vector2(w,0),head+Vector2(w*0.3,0)]),Color(1,0.73+0.05*i,0.34+0.12*i,0.11+i*0.08))
	draw_texture_rect(glow,Rect2(head-Vector2(60,60),Vector2(120,120)),false)
	for i in range(23):
		var fraction := fposmod(i*0.618 + age*0.92,1)
		var spark := ground.lerp(head,fraction)
		spark.x += sin(i*2.4+age*6)*(5+fraction*19)
		draw_line(spark,spark+Vector2(0,7+fraction*12),Color(1,0.85,0.54,0.62*(1-fraction)),1.8,true)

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
