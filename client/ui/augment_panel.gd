extends Control

signal chosen(id: int)
signal reroll_requested(slot: int)
signal guide_requested
signal closed

const Augments = preload("res://game/augments.gd")
const Art = preload("res://ui/art.gd")
const Phone = preload("res://ui/phone.gd")
const Choice = preload("res://ui/augment_choice.gd")
const Reroll = preload("res://ui/augment_reroll.gd")
const Ink = preload("res://ui/ink.gd")
const Portrait = preload("res://ui/character_art.gd")
var characters := []
var player_seat := 0
var players := []
const Search = preload("res://ui/augment_search.gd")
const PAGE_SIZE := 3
const CARD_GAP := 38
var brush := SystemFont.new()
var selecting := false
var submitted := false
var status: Label
var online := false
var local_draft := false
var offers := []
var rerolls := []
var extra_slots := []
var trade_title := ""
var trade_hint := ""
var faces: Array[Choice] = []
var refresh_buttons: Array[Reroll] = []
var waiting_slot := -1
var flipping := false
var ready_count := 0
var hand_number := 1
var owned_titles := PackedStringArray()
var page := 0
var search: Search
var tier := -1
var tiers: Array[Button] = []
var pages: Label
var empty: Label
var previous: Button
var next: Button
var font: Font

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	brush.font_names = PackedStringArray(Ink.BRUSH_FONTS)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_choices()

func _draw() -> void:
	var bounds := Phone.screen if Phone.active else Rect2(Vector2.ZERO, size)
	draw_texture_rect(Ink.LAKE,bounds,false,Color(0.72,0.91,1.0))
	draw_rect(bounds,Color("#02142362"))
	Ink.rule(self,Vector2(720,42 if Phone.active else 69),295,Ink.LINE,138)
	if not characters.is_empty():
		if not Phone.active:
			var hero: Dictionary = Portrait.Characters.ROSTER[characters[player_seat]]
			Art.centered(self,font,Rect2(381,124,678,37),hero.name+"　·　"+hero.hint,19,Ink.GOLD)
		for seat in 4:
			var own := seat==player_seat
			var x := (221-Phone.extra if seat<2 else 1010+Phone.extra)
			var y := (5 if Phone.active else 17)+(seat%2)*49
			var id: int = characters[seat]
			Portrait.avatar(self,Rect2(x,y,43,43),id)
			var who: String = "我" if own else players[seat]
			if who.length()>4: who=who.left(3)+"…"
			Portrait.line(self,font,Rect2(x+52,y,205,43),who+" · "+Portrait.Characters.ROSTER[id].name,22 if Phone.active else 19,Ink.GOLD if own else Art.IVORY)

func _label(value: String, pos: Vector2, extent: Vector2, font_size: int, ink: Color) -> Label:
	var node := Label.new()
	node.position = pos
	node.size = extent
	node.text = value
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.add_theme_font_override("font",brush if font_size >= 28 else font)
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", ink)
	node.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(node)
	return node

func _button(caption: String, rect: Rect2, action: Callable, ink := Art.GOLD) -> Button:
	var b := Button.new()
	b.text = caption
	b.position = rect.position
	b.size = rect.size
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size",27 if Phone.active else 20)
	for state in ["normal","hover","pressed","focus","disabled"]:
		b.add_theme_stylebox_override(state,Ink.skin(state))
	b.add_theme_color_override("font_color",ink)
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.pressed.connect(action)
	add_child(b)
	return b

func _build_choices() -> void:
	var heading := "选择海克斯" if trade_title.is_empty() else trade_title
	if Phone.active:
		_label(heading,Vector2(570,12),Vector2(300,59),43,Ink.PAPER)
		status = _label("",Vector2(211,72),Vector2(1018,41),25,Art.IVORY)
	else:
		_label(heading, Vector2(570, 42), Vector2(300, 54), 39, Ink.PAPER)
		status = _label("", Vector2(270, 94), Vector2(900, 30), 17, Art.DIM)
	if online:
		update_ready(ready_count)
	else:
		_build_filters()
	if guide_requested.has_connections():
		var guide := Rect2(37-Phone.extra,21,160,75) if Phone.active else Rect2(70,48,122,44)
		if not online:
			guide.position.x += 175 if Phone.active else 115
		_button("番型表",guide,guide_requested.emit,Art.IVORY)
	_show_page(0)

func _show_page(index: int) -> void:
	var ids := offers if online else search.results(tier)
	var page_count := maxi(1,ceili(float(ids.size()) / PAGE_SIZE))
	page = clampi(index,0,page_count-1)
	var count := mini(PAGE_SIZE, ids.size() - page * PAGE_SIZE)
	for choice in faces:
		remove_child(choice)
		choice.queue_free()
	faces.clear()
	var zoom := minf(1.22,(Phone.bounds().size.x-102)/(Choice.FACE_SIZE.x*3+2*CARD_GAP)) if Phone.active else 1.0
	var stride := (Choice.FACE_SIZE.x + CARD_GAP)*zoom
	for slot in range(count):
		var id := int(ids[page * PAGE_SIZE + slot])
		var choice := Choice.new()
		if not characters.is_empty(): choice.character = characters[player_seat]
		choice.card_id = id
		choice.numbered = not online
		choice.tier = Augments.CARDS[id].tier
		choice.resting_scale = Vector2.ONE*zoom
		choice.font = font
		choice.pressed.connect(_choose.bind(choice))
		add_child(choice)
		choice.set_anchors_and_offsets_preset(PRESET_CENTER, PRESET_MODE_KEEP_SIZE)
		choice.position.x += (slot - (count - 1) * 0.5) * stride
		faces.append(choice)
	if online:
		if not trade_title.is_empty():
			_button("保留原卡",Rect2(579,794,282,78) if Phone.active else Rect2(607,770,226,64),func(): closed.emit())
		elif offers.is_empty():
			_label("已选好，等待其他玩家…", Vector2(400, 392), Vector2(640, 90), 28, Art.IVORY)
		elif rerolls.size()==count:
			for slot in count:
				var b := Reroll.new()
				b.font = font
				b.name = "Reroll%d"%slot
				b.size = Vector2(220,78) if Phone.active else Vector2(186,60)
				b.position = Vector2(720+(slot-(count-1)*0.5)*stride-b.size.x/2,790 if Phone.active else 752)
				b.pressed.connect(_request_reroll.bind(slot))
				refresh_buttons.append(b)
				add_child(b)
			_update_inputs()
		return
	status.text = "测试模式　·　共 %d 张" % ids.size()
	pages.text = "%d / %d" % [page+1,page_count]
	empty.visible = ids.is_empty()
	previous.disabled = page == 0
	next.disabled = page+1 == page_count

func _build_filters() -> void:
	search = Search.new()
	search.setup(font,Rect2(37-Phone.extra,794,354,78) if Phone.active else Rect2(154,806,312,56))
	add_child(search)
	search.text_changed.connect(func(_value):
		if not selecting: _show_page(0))
	empty = _label("没有匹配的海克斯，试试其他关键词或品质",Vector2(235,400),Vector2(970,100),29,Ink.PAPER)
	for i in Choice.RANK.size():
		var box := Rect2(1049+Phone.extra+121*i,794,112,78) if Phone.active else Rect2(974+107*i,806,98,56)
		var tab := _button(Choice.RANK[i],box,_switch_tier.bind(i),Choice.TINTS[i])
		tab.toggle_mode = true
		tab.add_theme_stylebox_override("pressed",Ink.skin("pressed",true))
		tab.add_theme_stylebox_override("hover_pressed",Ink.skin("hover",true))
		tab.add_theme_color_override("font_pressed_color",Ink.INK)
		tab.add_theme_color_override("font_hover_pressed_color",Ink.INK)
		tiers.append(tab)
	if Phone.active:
		previous = _button("上一页",Rect2(428,794,191,78),_change_page.bind(-1))
		pages = _label("",Vector2(627,794),Vector2(186,78),27,Art.IVORY)
		next = _button("下一页",Rect2(821,794,191,78),_change_page.bind(1))
		_button("返回",Rect2(37-Phone.extra,21,160,75),func(): closed.emit())
		return
	previous = _button("上一页",Rect2(526,806,104,56),_change_page.bind(-1))
	pages = _label("",Vector2(656,806),Vector2(128,56),18,Art.DIM)
	next = _button("下一页",Rect2(810,806,104,56),_change_page.bind(1))
	_button("返回",Rect2(70,48,100,44),func(): closed.emit())

func _switch_tier(value: int) -> void:
	tier = -1 if tier==value else value
	for i in tiers.size():
		tiers[i].set_pressed_no_signal(tier==i)
	_show_page(0)

func update_ready(count: int) -> void:
	ready_count = count
	if not trade_title.is_empty():
		status.text = trade_hint
		return
	status.text = "第 %d 局　·　已选择 %d / 4" % [hand_number, ready_count]
	if local_draft:
		status.text = "第 %d / 5 局　·　选择一张加入本场" % hand_number
	if not owned_titles.is_empty():
		status.text += "　　 已持有　" + "、".join(owned_titles)
	if not characters.is_empty():
		status.position.x = 462
		status.size.x = 516
		if not owned_titles.is_empty():
			var summary := "第 %d 局"%hand_number if local_draft else "已选 %d / 4"%ready_count
			status.text = summary+"　·　已持有 " + "、".join(owned_titles)
		var pt := 21 if Phone.active else 17
		while pt>14 and font.get_string_size(status.text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>510:
			pt -= 1
		status.add_theme_font_size_override("font_size",pt)

func _change_page(step: int) -> void:
	if not online and not selecting:
		_show_page(page+step)

func _update_inputs() -> void:
	var locked := selecting or waiting_slot>=0
	for i in faces.size():
		faces[i].disabled = locked
		if i<refresh_buttons.size():
			refresh_buttons[i].present(not rerolls[i],locked,i==waiting_slot,faces[i].accessibility_name,i in extra_slots)

func _request_reroll(slot: int) -> void:
	if selecting or waiting_slot>=0 or not rerolls[slot]:
		return
	waiting_slot = slot
	_update_inputs()
	reroll_requested.emit(slot)

func retry_reroll() -> void:
	if waiting_slot>=0 and not flipping:
		waiting_slot = -1
		_update_inputs()

# Only the changed slot animates. Polls that just update the other players'
# ready count leave the current flip or confirmation untouched.
func update_offers(values: Array, flags: Array) -> bool:
	if offers==values and flags==rerolls:
		return true
	if selecting or flipping or values.size()!=faces.size() or flags.size()!=refresh_buttons.size():
		return false
	var changed := -1
	for i in values.size():
		if int(values[i])!=int(offers[i]):
			if changed>=0:
				return false
			changed = i
	offers = values.duplicate()
	rerolls = flags.duplicate()
	if changed>=0:
		_flip(changed)
	else:
		_update_inputs()
	return true

func _flip(slot: int) -> void:
	flipping = true
	waiting_slot = slot
	_update_inputs()
	await faces[slot].reroll_to(int(offers[slot])).finished
	flipping = false
	waiting_slot = -1
	_update_inputs()

func _choose(card: Choice) -> void:
	if selecting or waiting_slot>=0:
		return
	selecting = true
	if search:
		search.release_focus()
		search.editable = false
	_update_inputs()
	for child in get_children():
		if child is Choice:
			child.confirm_choice(child == card)
		elif child is Button:
			child.disabled = true
	await card.motion.finished
	submitted = true
	chosen.emit(card.card_id)
