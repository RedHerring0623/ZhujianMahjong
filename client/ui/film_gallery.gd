extends "res://ui/menu_style.gd"

signal closed

const Limit = preload("res://ui/limit_opening.gd")
const Shorts = preload("res://ui/short_film.gd")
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
const GROUPS := [88,64,48]
var player := VideoStreamPlayer.new()
var fallback := TextureRect.new()
var timeline := Node2D.new()
var tabs: Array[Button] = []
var group_index := 0
var short_group: bool:
	get: return GROUPS[group_index] != 88
var film_time := Limit.FILM_TIME
var covers := {}
var titles := POSTERS.keys()
var cards: Array[Button] = []
var active := 0
var sequence := false
var ended := false
var pause_button: Button
var play_all: Button
var replay_button: Button
var back: Button
var base := ColorRect.new()
var side := Rect2()
var swipe_start := Vector2.ZERO

func _ready() -> void:
	super()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base.color = Ink.SHADE
	base.size = SCREEN.size
	base.show_behind_parent = true
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)
	fallback.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fallback.show_behind_parent = true
	fallback.hide()
	add_child(fallback)
	player.expand = true
	player.size = SCREEN.size
	player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	player.show_behind_parent = true
	player.finished.connect(_finished)
	add_child(player)
	timeline.draw.connect(_draw_progress)
	add_child(timeline)
	back = button(self,"返回菜单",_close)
	back.tooltip_text = "返回菜单  Esc"
	pause_button = button(self,"暂停",_pause)
	pause_button.tooltip_text = "暂停或继续播放  空格"
	replay_button = button(self,"重播",_replay)
	play_all = button(self,"全部连播",_sequence)
	Ink.primary_button(play_all)
	var group := ButtonGroup.new()
	for i in GROUPS.size():
		var tab := button(self,"%d 番"%GROUPS[i],_group.bind(i))
		tab.toggle_mode = true
		tab.button_group = group
		tab.name = "Films%d"%GROUPS[i]
		tab.add_theme_color_override("font_pressed_color",Ink.GOLD)
		tabs.append(tab)
	tabs[0].button_pressed = true
	_build_strip()

func _group(index: int) -> void:
	if group_index == index:
		return
	group_index = index
	tabs[index].button_pressed = true
	film_time = Shorts.TIME if short_group else Limit.FILM_TIME
	titles = Shorts.titles_for(GROUPS[index]) if short_group else POSTERS.keys()
	for card in cards:
		remove_child(card)
		card.queue_free()
	cards.clear()
	_build_strip()

func _build_strip() -> void:
	covers.clear()
	for i in range(titles.size()):
		var title: String = titles[i]
		covers[title] = Shorts.poster(title) if short_group else POSTERS[title]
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
	layout_phone()
	_play(0)

func layout_phone() -> void:
	timeline.queue_redraw()
	if not Phone.active and not short_group:
		player.position = Vector2.ZERO
		player.size = SCREEN.size
		place(back,1258,31,137,48)
		place(pause_button,1007,606,99,49)
		place(replay_button,1121,606,99,49)
		place(play_all,1235,606,135,49)
		for i in tabs.size():
			place(tabs[i],225+i*117,29,104,49)
		queue_redraw()
		return
	base.position = Phone.screen.position
	base.size = Phone.screen.size
	var safe := Phone.bounds().grow(-38)
	var w := minf(1030,safe.size.x-474)
	player.size = Vector2(w,w*900/1440)
	player.position = Vector2(safe.position.x,348-player.size.y/2)
	fallback.position = player.position
	fallback.size = player.size
	side = Rect2(safe.position.x+w+34,42,safe.size.x-w-34,617)
	place(back,side.end.x-166,42,166,80)
	place(pause_button,side.position.x,461,(side.size.x-20)/2,82)
	place(replay_button,side.get_center().x+10,461,(side.size.x-20)/2,82)
	place(play_all,side.position.x,561,side.size.x,85)
	var tab_width := (side.size.x-12*(tabs.size()-1))/tabs.size()
	for i in tabs.size():
		place(tabs[i],side.position.x+i*(tab_width+12),138,tab_width,72)
	var step := minf(264,safe.size.x/cards.size())
	var zoom := minf(1.27,(step-20)/172)
	var left := safe.get_center().x - step*cards.size()/2
	for i in range(cards.size()):
		cards[i].scale = Vector2.ONE*zoom
		cards[i].position = Vector2(left+(i+0.5)*step-86*zoom,791-59*zoom)
		if Phone.active:
			cards[i].tooltip_text = ""
	if Phone.active:
		back.tooltip_text = ""
	queue_redraw()

func _input(event: InputEvent) -> void:
	if Phone.active and event is InputEventScreenTouch and event.index == 0:
		var point: Vector2 = make_input_local(event).position
		if event.pressed:
			swipe_start = point
		elif player.get_rect().has_point(swipe_start) and not event.canceled:
			var delta: Vector2 = point-swipe_start
			if absf(delta.x)>105 and absf(delta.x)>absf(delta.y)*1.5:
				_play(posmod(active-signi(int(delta.x)),titles.size()))
		return
	if not is_visible_in_tree() or not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_ESCAPE: _close()
		KEY_PAGEUP,KEY_PAGEDOWN:
			var direction := 1 if event.keycode==KEY_PAGEDOWN else -1
			_group(posmod(group_index+direction,tabs.size()))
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
	var title: String = titles[active]
	player.stream = Shorts.stream(title) if short_group else Limit.FILMS[title]
	player.visible = player.stream != null
	fallback.hide()
	if player.stream == null:
		_unavailable()
		return
	player.play()
	set_process(true)
	_sync_controls()

func _unavailable() -> void:
	player.hide()
	fallback.texture = covers[titles[active]]
	fallback.show()
	ended = true
	sequence = false
	set_process(false)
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
	if Phone.active:
		pause_button.tooltip_text = ""
	for b in cards:
		b.queue_redraw()
	timeline.queue_redraw()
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
	if not player.is_playing() and not player.paused and not ended:
		_unavailable()
	elif player.stream_position >= film_time:
		_finished()
	# Only the playhead changes per frame. Keep the caption and fan notes cached.
	timeline.queue_redraw()

func _paint_card(b: Button, i: int) -> void:
	var area := Rect2(Vector2.ZERO,b.size)
	var focus := b.has_focus() or b.is_hovered()
	var selected := active == i
	var color := Ink.GOLD if selected else (Ink.PAPER if focus else Ink.LINE)
	b.draw_rect(area,Ink.SHADE)
	b.draw_texture_rect(covers[titles[i]],Rect2(0,0,172,107),false,Color.WHITE if selected or focus else Color(0.72,0.78,0.81))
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
	if Phone.active or short_group:
		_draw_side()
		return
	_shade(self,Rect2(0,416,1440,312),0,0.98)
	draw_rect(Rect2(0,728,1440,172),Color(Ink.SHADE,0.98))
	Ink.stroke(self,Rect2(17,17,598,72))
	Art.centered(self,heading,Rect2(30,25,181,56),"番型鉴赏",33,Ink.PAPER)
	draw_line(Vector2(203,42),Vector2(203,66),Ink.GOLD,1,true)
	Art.label(self,heading,Vector2(68,609),titles[active],66,Ink.PAPER)
	Art.label(self,font,Vector2(73,651),Guide.NOTES[titles[active]],23,Color("#e1e9d8"))
	Art.centered(self,font,Rect2(0,851,1440,36),"←  →  切换番型　　　PgUp / PgDn  切组　　　空格  "+pause_button.text+"　　　Esc  返回菜单",17,Art.DIM)

func _draw_progress() -> void:
	var compact := Phone.active or short_group
	var start := Vector2(player.position.x,689) if compact else Vector2(70,686)
	var length := player.size.x if compact else 1300.0
	var progress := 1.0 if ended else clampf(player.stream_position/film_time,0,1)
	var point := start+Vector2.RIGHT*(length*progress)
	timeline.draw_line(start,start+Vector2.RIGHT*length,Ink.LINE,2 if compact else 1.3)
	timeline.draw_line(start,point,Ink.GOLD,3 if compact else 2)
	Ink.diamond(timeline,point,6 if compact else 4.8,Ink.PAPER)

func _draw_side() -> void:
	var frame := player.get_rect()
	draw_rect(frame.grow(3),Ink.LINE,false,2)
	if fallback.visible:
		Ink.stroke(self,Rect2(frame.get_center().x-238,frame.end.y-85,476,63))
		Art.centered(self,font,Rect2(frame.get_center().x-226,frame.end.y-82,452,56),"短片不可用，当前为封面",24,Ink.PAPER)
	var x := side.position.x
	Art.label(self,heading,Vector2(x,96),"番型鉴赏",36,Ink.PAPER)
	Art.centered(self,font,Rect2(x+148,46,side.size.x-316,72),"%02d / %02d" % [active+1,cards.size()],24,Ink.GOLD)
	Ink.rule(self,Vector2(side.get_center().x,223),side.size.x/2,Ink.LINE)
	Art.label(self,heading,Vector2(x,291),titles[active],56,Ink.PAPER)
	draw_multiline_string(font,Vector2(x,350),Guide.NOTES[titles[active]],HORIZONTAL_ALIGNMENT_LEFT,side.size.x,29,3,Art.IVORY,Art.WRAP)
