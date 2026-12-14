extends Control

signal chosen(id: int)
signal closed

const Augments = preload("res://game/augments.gd")
const Art = preload("res://ui/art.gd")
const Phone = preload("res://ui/phone.gd")
const ICONS := {
	Augments.Id.DRAGONS: preload("res://assets/augments/dragons.png"),
	Augments.Id.LAST_DANCE: preload("res://assets/augments/dance.png"),
	Augments.Id.REFORGE: preload("res://assets/augments/reforge.png"),
	Augments.Id.PANDORA: preload("res://assets/augments/pandora.png"),
	Augments.Id.ONES: preload("res://assets/augments/ones.png"),
	Augments.Id.QUICK_START: preload("res://assets/augments/quick_start.png"),
	Augments.Id.PATH: preload("res://assets/augments/path.png"),
	Augments.Id.ASCENSION: preload("res://assets/augments/ascension.png"),
	Augments.Id.GRAB_BAG: preload("res://assets/augments/grab_bag.png"),
	Augments.Id.CHARACTERS: preload("res://assets/augments/suit.png"),
	Augments.Id.DOTS: preload("res://assets/augments/suit.png"),
	Augments.Id.BAMBOO: preload("res://assets/augments/suit.png"),
	Augments.Id.WORTH_WAITING: preload("res://assets/augments/worth_waiting.png"),
	Augments.Id.TRICK_BAG: preload("res://assets/augments/trick_bag.png"),
	Augments.Id.STARGAZE: preload("res://assets/augments/stargaze.png"),
	Augments.Id.SOLO: preload("res://assets/augments/solo.png"),
	Augments.Id.OPEN_HAND: preload("res://assets/augments/open_hand.png"),
	Augments.Id.HEROIC: preload("res://assets/augments/heroic.png"),
	Augments.Id.GLUTTON: preload("res://assets/augments/glutton.png"),
	Augments.Id.GROWTH: preload("res://assets/augments/ascension.png"),
	Augments.Id.FORGE: preload("res://assets/augments/hammer.svg"),
	Augments.Id.CHEF: preload("res://assets/augments/spatula.svg"),
	Augments.Id.COPY: preload("res://assets/augments/duplicator.svg"),
	Augments.Id.SWAP_CHARACTERS: preload("res://assets/augments/swap_suit.png"),
	Augments.Id.SWAP_DOTS: preload("res://assets/augments/swap_suit.png"),
	Augments.Id.SWAP_BAMBOO: preload("res://assets/augments/swap_suit.png"),
	Augments.Id.GUIDED_DRAW: preload("res://assets/augments/lucky_gloves.png"),
	Augments.Id.ORACLE: preload("res://assets/augments/stargaze.png"),
}
const Choice = preload("res://ui/augment_choice.gd")
const Ink = preload("res://ui/ink.gd")
const PAGE_SIZE := 3
const CARD_GAP := 38
var brush := SystemFont.new()
var selecting := false
var submitted := false
var status: Label
var online := false
var local_draft := false
var offers := []
var ready_count := 0
var hand_number := 1
var owned_titles := PackedStringArray()
var page := 0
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
	if Phone.active:
		_label("选择海克斯",Vector2(570,12),Vector2(300,59),43,Ink.PAPER)
		status = _label("",Vector2(211,72),Vector2(1018,41),25,Art.IVORY)
	else:
		_label("选择海克斯", Vector2(570, 42), Vector2(300, 54), 39, Ink.PAPER)
		status = _label("", Vector2(270, 94), Vector2(900, 30), 17, Art.DIM)
	if online:
		update_ready(ready_count)
	else:
		status.text = "测试模式"
	var ids := offers if online else Augments.CARDS.keys()
	var page_count := ceili(float(ids.size()) / PAGE_SIZE)
	var count := mini(PAGE_SIZE, ids.size() - page * PAGE_SIZE)
	var zoom := minf(1.22,(Phone.bounds().size.x-102)/(Choice.FACE_SIZE.x*3+2*CARD_GAP)) if Phone.active else 1.0
	var stride := (Choice.FACE_SIZE.x + CARD_GAP)*zoom
	for slot in range(count):
		var id := int(ids[page * PAGE_SIZE + slot])
		var choice := Choice.new()
		choice.card_id = id
		choice.tier = Augments.CARDS[id].tier
		choice.resting_scale = Vector2.ONE*zoom
		choice.font = font
		choice.pressed.connect(_choose.bind(choice))
		add_child(choice)
		choice.set_anchors_and_offsets_preset(PRESET_CENTER, PRESET_MODE_KEEP_SIZE)
		choice.position.x += (slot - (count - 1) * 0.5) * stride
	if online:
		if offers.is_empty():
			_label("已选好，等待其他玩家…", Vector2(400, 392), Vector2(640, 90), 28, Art.IVORY)
		return
	if Phone.active:
		_button("上一页",Rect2(428,794,191,78),_change_page.bind(-1)).disabled = page == 0
		_label("%d / %d" % [page+1,page_count],Vector2(627,794),Vector2(186,78),27,Art.IVORY)
		_button("下一页",Rect2(821,794,191,78),_change_page.bind(1)).disabled = page+1 == page_count
		_button("返回",Rect2(37-Phone.extra,21,160,75),func(): closed.emit())
		return
	_button("上一页", Rect2(526, 812, 104, 44), _change_page.bind(-1)).disabled = page == 0
	_label("%d / %d" % [page + 1, page_count], Vector2(656, 812), Vector2(128, 44), 18, Art.DIM)
	_button("下一页", Rect2(810, 812, 104, 44), _change_page.bind(1)).disabled = page + 1 == page_count
	_button("返回", Rect2(70, 48, 100, 44), func(): closed.emit())

func update_ready(count: int) -> void:
	ready_count = count
	status.text = "第 %d 局　·　已选择 %d / 4" % [hand_number, ready_count]
	if local_draft:
		status.text = "第 %d / 5 局　·　选择一张加入本场" % hand_number
	if not owned_titles.is_empty():
		status.text += "　　 已持有　" + "、".join(owned_titles)

func _change_page(step: int) -> void:
	page += step
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_build_choices()

func _choose(card: Choice) -> void:
	if selecting:
		return
	selecting = true
	for child in get_children():
		if child is Choice:
			child.confirm_choice(child == card)
		elif child is Button:
			child.disabled = true
	await card.motion.finished
	submitted = true
	chosen.emit(card.card_id)
