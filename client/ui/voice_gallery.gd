extends "res://ui/menu_style.gd"

signal closed
const Voice = preload("res://ui/character_voice.gd")
const Lines = preload("res://ui/voice_script.gd")
const Portrait = preload("res://ui/character_art.gd")
const SECTIONS := ["选角开局","吃碰杠","报听与技能","胡牌","局末总评","报牌"]
const START := [0,5,12,19,25,30]
const SUITS := ["万子","筒子","条子","字牌"]

var role := Portrait.Characters.FIRST_PICK
var section := 0
var suit := 0
var playing := -1
var continuous := false
var speaker := Voice.new()
var portraits := {}
var tabs := []
var suits := []
var rows := {}
var play_group: Button
var japanese := SystemFont.new()

func _ready() -> void:
	super()
	name = "VoiceGallery"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	add_child(speaker)
	japanese.font_names = PackedStringArray(["Yu Gothic","Meiryo","Hiragino Sans","Noto Sans CJK JP","Microsoft YaHei UI"])
	place(button(self,"返回主菜单",_close),1164,10,224,70)
	for id in Portrait.Characters.ROSTER:
		var b := _card("Role%d"%id,_choose.bind(id),_draw_role.bind(id))
		b.accessibility_name = Portrait.Characters.ROSTER[id].name
		place(b,52+portraits.size()*270,91,256,87)
		portraits[id] = b
	for i in SECTIONS.size():
		var b := button(self,SECTIONS[i],_section.bind(i))
		b.name = "Section%d"%i
		b.add_theme_font_size_override("font_size",25 if Phone.active else 23)
		place(b,426+162*i,202,152,72)
		tabs.append(b)
	for i in SUITS.size():
		var b := button(self,SUITS[i],_suit.bind(i))
		b.add_theme_font_size_override("font_size",25 if Phone.active else 22)
		place(b,426+243*i,289,233,72)
		suits.append(b)
	play_group = button(self,"连播本组",_toggle_group)
	Ink.primary_button(play_group)
	place(play_group,74,767,304,73)
	_refresh()

func _card(tag: String, action: Callable, paint: Callable) -> BaseButton:
	var b := BaseButton.new()
	b.name = tag
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.pressed.connect(action)
	b.draw.connect(paint.bind(b))
	for change in [b.mouse_entered,b.mouse_exited,b.focus_entered,b.focus_exited]:
		change.connect(b.queue_redraw)
	add_child(b)
	return b

func _prefix() -> String:
	return Voice.BANKS[role].prefix

func _choose(id: int) -> void:
	if role==id: return
	role = id
	_refresh()

func _section(index: int) -> void:
	if section==index: return
	section = index
	_refresh()

func _suit(index: int) -> void:
	if suit==index: return
	suit = index
	_refresh()

func _mark_tab(b: Button, active: bool) -> void:
	for state in ["normal","hover","pressed","focus"]:
		b.add_theme_stylebox_override(state,Ink.skin(state,active))
		b.add_theme_color_override("font_"+state+"_color" if state!="normal" else "font_color",Ink.INK if active else Ink.PAPER)

func _refresh() -> void:
	_stop()
	for b in portraits.values(): b.queue_redraw()
	var tiles := section==SECTIONS.size()-1
	for i in tabs.size(): _mark_tab(tabs[i],section==i)
	for i in suits.size():
		suits[i].visible = tiles
		_mark_tab(suits[i],suit==i)
	for b in rows.values():
		remove_child(b)
		b.queue_free()
	rows.clear()
	var first: int = 30+suit*9 if tiles else START[section]
	var end: int = mini(first+9,64) if tiles else START[section+1]
	var stride := 577.0/(end-first)
	for i in range(first,end):
		var entry := Lines.line(_prefix(),i)
		var code := _prefix()+Lines.take(i)
		var b := _card(code,_press.bind(i),_draw_line.bind(i,entry,code))
		b.accessibility_name = "播放 "+code+"　"+"　".join(entry)
		var j := i-first
		if tiles:
			place(b,426+(j%3)*324,375+(j/3)*164,314,154)
		else:
			place(b,426,290+roundf(j*stride),962,floorf(stride)-7)
		rows[i] = b
	queue_redraw()

func _stop() -> void:
	speaker.stop()
	if rows.has(playing): rows[playing].queue_redraw()
	playing = -1
	continuous = false
	play_group.text = "连播本组"
	set_process(false)
	queue_redraw()

func _play(index: int, sequence: bool) -> void:
	_stop()
	speaker.audition(role,Lines.take(index))
	if not speaker.player or not speaker.player.playing: return
	playing = index
	continuous = sequence
	play_group.text = "停止播放"
	rows[index].queue_redraw()
	set_process(true)

func _press(index: int) -> void:
	if playing==index: _stop()
	else: _play(index,false)

func _toggle_group() -> void:
	if playing>=0: _stop()
	else: _play(rows.keys().front(),true)

func _process(_delta: float) -> void:
	if playing<0: return
	if speaker.player.playing:
		rows[playing].queue_redraw()
		queue_redraw()
	elif continuous and rows.has(playing+1):
		_play(playing+1,true)
	else:
		_stop()

func _close() -> void:
	_stop()
	hide()
	closed.emit()
	queue_free()

func _unhandled_key_input(event: InputEvent) -> void:
	if not Phone.active and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_close()

func layout_phone() -> void:
	queue_redraw()

func _draw_role(b: BaseButton, id: int) -> void:
	var hero: Dictionary = Portrait.Characters.ROSTER[id]
	var selected := role==id
	var hot := b.is_hovered() or b.has_focus()
	var area := Rect2(Vector2.ZERO,b.size)
	Art.box(b,area,Color("#184845") if selected or hot else Color("#081f25ed"),5,Ink.GOLD if selected else (Ink.PAPER if hot else Ink.LINE))
	Portrait.avatar(b,Rect2(9,9,69,69),id)
	Art.label(b,heading,Vector2(94,39),hero.name,30,Ink.PAPER)
	var lang := "日语" if Voice.BANKS[id].prefix=="AM" else "普通话"
	Art.label(b,font,Vector2(95,68),lang+"  ·  64 条",20,Ink.GOLD if selected else Art.DIM)
	if selected:
		b.draw_line(Vector2(3,85),Vector2(253,85),Ink.GOLD,3)
		Ink.diamond(b,Vector2(232,27),6,Ink.GOLD)

func _draw_line(b: BaseButton, i: int, entry: Array, code: String) -> void:
	var active := i==playing
	var hot := b.is_hovered() or b.has_focus()
	var area := Rect2(Vector2.ZERO,b.size)
	var mid := area.size.y*0.5
	var jp := entry.size()==3
	var rim := Ink.GOLD if active else (Ink.JADE if hot else Color("#466967"))
	Art.box(b,area,Color("#164743") if active or hot else Color("#082529f7"),5,rim)
	if i>=30:
		Art.face(b,Rect2(18,24,78,106),i-30)
		Art.label(b,font,Vector2(115,45),code,19,Art.DIM)
		Portrait.line(b,japanese if jp else font,Rect2(114,54,138,42),entry[1],27,Ink.PAPER)
		if jp or entry[0]!=entry[1]:
			Art.label(b,font,Vector2(115,123),entry[0],22,Ink.JADE)
	else:
		Art.label(b,font,Vector2(23,mid-5),code,18,Art.DIM)
		Portrait.line(b,font,Rect2(22,mid-4,169,34),entry[0],23,Ink.GOLD)
		b.draw_line(Vector2(199,14),Vector2(199,b.size.y-14),Color(rim,0.7))
		Portrait.line(b,japanese if jp else font,Rect2(221,mid-(36 if jp else 22),652,44),entry[1],26 if Phone.active else 24,Ink.PAPER)
		if jp:
			Portrait.line(b,font,Rect2(222,mid+2,651,33),entry[2],23 if Phone.active else 21,Ink.JADE)
	var p := Vector2(b.size.x-46,mid)
	var ink := Ink.GOLD if active or hot else Ink.JADE
	b.draw_arc(p,22,0,TAU,40,ink,1.5,true)
	if active:
		b.draw_rect(Rect2(p-Vector2(7,7),Vector2(14,14)),ink)
	else:
		b.draw_colored_polygon(PackedVector2Array([p+Vector2(-5,-10),p+Vector2(10,0),p+Vector2(-5,10)]),ink)

func _draw() -> void:
	var screen := Phone.screen if Phone.active else Rect2(Vector2.ZERO,Phone.BASE)
	draw_texture_rect(Ink.LAKE,screen,false)
	draw_rect(screen,Color("#01171d99"))
	Ink.rule(self,Vector2(720,44),334,Ink.LINE,130)
	Art.centered(self,heading,Rect2(491,7,458,70),"角色语音",47,Ink.PAPER)
	var hero: Dictionary = Portrait.Characters.ROSTER[role]
	Ink.panel(self,Rect2(52,202,348,658),Color("#09272af9"),Ink.LINE)
	draw_texture_rect(Portrait.portrait(role),Rect2(60,210,332,443),false)
	Portrait.wash(self,Rect2(60,505,332,148),Color(Ink.INK,0),Color(Ink.INK,0.98))
	Art.label(self,heading,Vector2(82,629),hero.name,39,Ink.PAPER)
	Art.label(self,font,Vector2(231,625),hero.trade,22,Ink.GOLD)
	if playing>=0:
		var code := Lines.take(playing)
		var start := float(Voice.BANKS[role].by_take[code][1])
		var length := maxf(0.01,speaker.player.stream.get_length()-start)
		var elapsed := clampf(speaker.player.get_playback_position()-start,0,length)
		var caption: String = _prefix()+code+"   "+Lines.line(_prefix(),playing)[0]
		Portrait.line(self,font,Rect2(76,663,302,39),caption,23,Ink.PAPER,true)
		var bar := Rect2(78,721,197,4)
		draw_rect(bar,Color("#38615e"))
		bar.size.x *= elapsed/length
		draw_rect(bar,Ink.JADE)
		Ink.diamond(self,bar.end-Vector2(0,2),5,Ink.GOLD)
		Art.label(self,font,Vector2(291,730),"%.1f 秒"%length,20,Art.IVORY)
	else:
		Art.centered(self,font,Rect2(69,667,314,34),"点选任意一条试听",23,Ink.PAPER)
		Art.centered(self,font,Rect2(69,709,314,33),"30 句台词   ·   34 条报牌",21,Art.DIM)
