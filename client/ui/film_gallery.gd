extends "res://ui/menu_style.gd"

signal closed

const Limit = preload("res://ui/limit_opening.gd")
const Guide = preload("res://game/fan_guide.gd")
# Only one player is active. The strip uses stills baked from the same camera.
const POSTERS := {
	"九莲宝灯":preload("res://assets/settlement/limit/lotus.webp"),
	"大四喜":preload("res://assets/settlement/limit/winds.webp"),
	"大三元":preload("res://assets/settlement/limit/dragons.webp"),
	"绿一色":preload("res://assets/settlement/limit/bamboo.webp"),
	"四杠":preload("res://assets/settlement/limit/pillars.webp"),
	"连七对":preload("res://assets/settlement/limit/koi.webp"),
	"十三幺":preload("res://assets/settlement/limit/orphans.webp"),
}
const SCREEN := Rect2(0,0,1440,900)
var player := VideoStreamPlayer.new()
var titles := POSTERS.keys()
var cards: Array[Button] = []
var active := 0
var sequence := false
var ended := false
var pause_button: Button
var play_all: Button
var replay_button: Button
var back: Button

func _ready() -> void:
	super()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var base := ColorRect.new()
	base.color = Ink.SHADE
	base.size = SCREEN.size
	base.show_behind_parent = true
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)
	player.expand = true
	player.size = SCREEN.size
	player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	player.show_behind_parent = true
	player.finished.connect(_finished)
	add_child(player)
	back = button(self,"返回菜单",_close)
	back.tooltip_text = "返回菜单  Esc"
	place(back,1258,31,137,48)
	pause_button = button(self,"暂停",_pause)
	pause_button.tooltip_text = "暂停或继续播放  空格"
	place(pause_button,1007,606,99,49)
	replay_button = button(self,"重播",_replay)
	place(replay_button,1121,606,99,49)
	play_all = button(self,"全部连播",_sequence)
	place(play_all,1235,606,135,49)
	Ink.primary_button(play_all)
	for i in range(titles.size()):
		var b := Button.new()
		b.accessibility_name = titles[i]
		b.tooltip_text = titles[i]+"　"+Guide.NOTES[titles[i]]
		b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		b.pressed.connect(_play.bind(i))
		for state in ["normal","hover","pressed","focus"]:
			b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		b.draw.connect(_paint_card.bind(b,i))
		cards.append(b)
		add_child(b)
		place(b,70+188*i,722,172,118)
	_play(0)

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_ESCAPE: _close()
		KEY_LEFT: _play(posmod(active-1,titles.size()))
		KEY_RIGHT: _play((active+1)%titles.size())
		KEY_SPACE: _pause()
		_: return
	get_viewport().set_input_as_handled()

func _play(index: int, continuous := false) -> void:
	active = index
	ended = false
	sequence = continuous
	player.stop()
	player.paused = false
	player.stream = Limit.FILMS[titles[active]]
	player.play()
	set_process(true)
	_sync_controls()

func _sequence() -> void:
	if sequence:
		sequence = false
		_sync_controls()
	else:
		_play(0,true)

func _pause() -> void:
	if ended:
		_play((active+1)%titles.size())
		return
	player.paused = not player.paused
	set_process(not player.paused)
	_sync_controls()

func _replay() -> void:
	_play(active)

func _finished() -> void:
	if ended:
		return
	if sequence and active+1 < titles.size():
		_play(active+1,true)
		return
	ended = true
	sequence = false
	player.paused = true
	set_process(false)
	_sync_controls()

func _sync_controls() -> void:
	play_all.text = "停止连播" if sequence else "全部连播"
	pause_button.text = "下一部" if ended else ("继续" if player.paused else "暂停")
	pause_button.tooltip_text = "下一部  空格" if ended else "暂停或继续播放  空格"
	for b in cards:
		b.queue_redraw()
	queue_redraw()

func _close() -> void:
	player.stop()
	player.stream = null
	hide()
	closed.emit()
	queue_free()

func _process(_delta: float) -> void:
	# Theora can hold the last frame while its audio buffer drains. Use the
	# same film boundary as the in-game settlement for uninterrupted playback.
	if player.stream_position >= Limit.FILM_TIME:
		_finished()
	queue_redraw()

func _paint_card(b: Button, i: int) -> void:
	var area := Rect2(Vector2.ZERO,b.size)
	var focus := b.has_focus() or b.is_hovered()
	var selected := active == i
	var color := Ink.GOLD if selected else (Ink.PAPER if focus else Ink.LINE)
	b.draw_rect(area,Ink.SHADE)
	b.draw_texture_rect(POSTERS[titles[i]],Rect2(0,0,172,107),false,Color.WHITE if selected or focus else Color(0.72,0.78,0.81))
	_shade(b,Rect2(0,51,172,62),0.0,1.0)
	b.draw_rect(area,color,false,2.4 if selected else 1.2)
	if selected:
		b.draw_rect(area.grow(4),Color(Ink.GOLD,0.68),false,1)
		Ink.diamond(b,Vector2(86,-5),5.5,Ink.GOLD)
	if focus:
		b.draw_rect(area.grow(-3),Ink.PAPER,false,1)
	Art.centered(b,heading,Rect2(0,78,172,35),titles[i],25,Ink.GOLD if selected else Ink.PAPER)

func _shade(canvas: CanvasItem, r: Rect2, start: float, end: float) -> void:
	var a := Color(Ink.SHADE,start)
	var b := Color(Ink.SHADE,end)
	canvas.draw_polygon(PackedVector2Array([r.position,Vector2(r.end.x,r.position.y),r.end,Vector2(r.position.x,r.end.y)]),PackedColorArray([a,a,b,b]))

func _draw() -> void:
	_shade(self,Rect2(0,416,1440,312),0,0.98)
	draw_rect(Rect2(0,728,1440,172),Color(Ink.SHADE,0.98))
	Ink.stroke(self,Rect2(17,17,365,72))
	Art.centered(self,heading,Rect2(30,25,181,56),"番型鉴赏",33,Ink.PAPER)
	draw_line(Vector2(203,42),Vector2(203,66),Ink.GOLD,1,true)
	Art.centered(self,font,Rect2(204,28,117,51),"88 番",22,Ink.GOLD)
	Art.label(self,heading,Vector2(68,609),titles[active],66,Ink.PAPER)
	Art.label(self,font,Vector2(73,651),Guide.NOTES[titles[active]],23,Color("#e1e9d8"))
	var start := Vector2(70,686)
	var length := 1300.0
	var progress := 1.0 if ended else clampf(player.stream_position/Limit.FILM_TIME,0,1)
	var point := start + Vector2.RIGHT * (length*progress)
	draw_line(start,start+Vector2.RIGHT*length,Ink.LINE,1.3)
	draw_line(start,point,Ink.GOLD,2)
	Ink.diamond(self,point,4.8,Ink.PAPER)
	Art.centered(self,font,Rect2(0,851,1440,36),"←  →  切换番型　　　空格  "+pause_button.text+"　　　Esc  返回菜单",17,Art.DIM)
