extends TextureRect

const Cards = preload("res://game/augments.gd")
const CardPanel = preload("res://ui/augment_panel.gd")
const Ink = preload("res://ui/ink.gd")
const Art = preload("res://ui/art.gd")
const SLOT_WIDTH := 320
const SLOT_PADDING := 12

var cards := PackedInt32Array()
var progress := {}
var cards_available := true
var font: Font

func _ready() -> void:
	texture = preload("res://assets/augments/hex_badge.png")
	expand_mode = EXPAND_IGNORE_SIZE
	stretch_mode = STRETCH_KEEP_ASPECT_CENTERED
	mouse_filter = MOUSE_FILTER_STOP

func _make_custom_tooltip(_text: String) -> Object:
	if not cards_available:
		return _label("服务端未提供该玩家的海克斯选择",16,Art.IVORY)
	var slots := VBoxContainer.new()
	slots.add_theme_constant_override("separation", 6)
	for i in range(3):
		var slot := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(4)
		style.set_border_width_all(1)
		style.set_content_margin_all(SLOT_PADDING)
		style.bg_color = Ink.SHADE
		style.border_color = Ink.LINE
		slot.add_theme_stylebox_override("panel",style)
		slot.custom_minimum_size = Vector2(SLOT_WIDTH,96)
		slots.add_child(slot)
		if i >= cards.size() or not Cards.CARDS.has(cards[i]):
			continue
		var card := cards[i]
		style.bg_color = Ink.INK
		style.border_color = Cards.CARDS[card].color.darkened(0.23)
		var column := VBoxContainer.new()
		slot.add_child(column)
		var header := HBoxContainer.new()
		header.add_theme_constant_override("separation",8)
		column.add_child(header)
		var icon := TextureRect.new()
		icon.texture = CardPanel.ICONS[card]
		icon.custom_minimum_size = Vector2(38,38)
		icon.expand_mode = EXPAND_IGNORE_SIZE
		icon.stretch_mode = STRETCH_KEEP_ASPECT_CENTERED
		header.add_child(icon)
		header.add_child(_label(Cards.CARDS[card].title,18,Cards.CARDS[card].color))
		var rule := _label(Cards.rule(card),16,Art.IVORY)
		# PopupPanel measures the label before its containers run their first layout.
		rule.size.x = SLOT_WIDTH - 2 * SLOT_PADDING
		rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(rule)
		if progress.has(card):
			column.add_child(_label(progress[card],15,Art.GOLD))
	return slots

func _label(value: String, pt: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_override("font",font)
	label.add_theme_font_size_override("font_size",pt)
	label.add_theme_color_override("font_color",color)
	return label
