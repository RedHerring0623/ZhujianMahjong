extends Control

signal chosen(id: int)
signal closed

const Augments = preload("res://game/augments.gd")
const Art = preload("res://ui/art.gd")
const ICONS := [null, preload("res://assets/augments/dragons.png"), preload("res://assets/augments/dance.png"),
	preload("res://assets/augments/reforge.png"), preload("res://assets/augments/pandora.png")]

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
	for id in range(1,Augments.NAMES.size()):
		var pos := Vector2(175 + ((id-1)%2)*559, 281 + ((id-1)/2)*178)
		var b := _button(Augments.NAMES[id],Rect2(pos,Vector2(531,155)),_choose.bind(id),Augments.COLORS[id])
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
		_label(Augments.RULES[id],pos+Vector2(25,69),Vector2(480,72),18,Art.IVORY)
	_button("返回",Rect2(1082,691,170,50),func(): closed.emit())

func _choose(id: int) -> void:
	chosen.emit(id)
