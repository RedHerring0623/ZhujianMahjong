extends Control

signal chosen(id: int)
signal closed

const Augments = preload("res://game/augments.gd")
const Art = preload("res://ui/art.gd")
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
const PAGE_SIZE := 4
var page := 0
var font: Font

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_choices()

func _draw() -> void:
	draw_rect(Rect2(0, 0, 1440, 900), Color("#081c19ec"))
	Art.box(self, Rect2(118,112,1204,672), Color("#153a33"), 18, Art.LINE)

func _label(value: String, pos: Vector2, extent: Vector2, font_size: int, ink: Color) -> void:
	var node := Label.new()
	node.position = pos
	node.size = extent
	node.text = value
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.add_theme_font_override("font", font)
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", ink)
	node.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(node)

func _button(caption: String, rect: Rect2, action: Callable, ink := Art.GOLD) -> Button:
	var b := Button.new()
	b.text = caption
	b.position = rect.position
	b.size = rect.size
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 20)
	for state in ["normal","hover","pressed","focus"]:
		var skin := StyleBoxFlat.new()
		skin.set_corner_radius_all(9)
		skin.set_border_width_all(1)
		skin.border_color = ink
		skin.bg_color = Color("#21473f") if state == "normal" else Color("#326257")
		b.add_theme_stylebox_override(state, skin)
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.pressed.connect(action)
	add_child(b)
	return b

func _build_choices() -> void:
	_label("海克斯测试", Vector2(175,142), Vector2(700,52), 36, Art.IVORY)
	_label("任选一项开始新的测试牌局，本盘由你持有。", Vector2(177,202), Vector2(940,40), 20, Art.DIM)
	var ids := Augments.CARDS.keys()
	var page_count := ceili(float(ids.size()) / PAGE_SIZE)
	for slot in range(PAGE_SIZE):
		var index := page * PAGE_SIZE + slot
		if index >= ids.size():
			break
		var id: int = ids[index]
		var card: Dictionary = Augments.CARDS[id]
		var pos := Vector2(175 + (slot % 2) * 559, 281 + (slot / 2) * 178)
		var b := _button(card.title, Rect2(pos,Vector2(531,155)), _choose.bind(id), card.color)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		for state in ["normal","hover","pressed","focus"]:
			var skin := b.get_theme_stylebox(state)
			skin.content_margin_left = 90
			skin.content_margin_bottom = 70
		var icon := TextureRect.new()
		icon.texture = ICONS[id]
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.size = Vector2(51,51)
		icon.position = Vector2(24,18)
		icon.mouse_filter = MOUSE_FILTER_IGNORE
		b.add_child(icon)
		_label(Augments.rule(id),pos+Vector2(25,66),Vector2(485,79),18,Art.IVORY)
	_button("上一页",Rect2(175,691,118,50),_change_page.bind(-1)).disabled = page == 0
	_label("%d / %d" % [page + 1, page_count],Vector2(318,691),Vector2(72,50),20,Art.IVORY)
	_button("下一页",Rect2(386,691,118,50),_change_page.bind(1)).disabled = page + 1 == page_count
	_button("返回",Rect2(1082,691,170,50),func(): closed.emit())

func _change_page(step: int) -> void:
	page += step
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_build_choices()

func _choose(id: int) -> void:
	chosen.emit(id)
