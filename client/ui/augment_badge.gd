extends TextureRect

const Cards = preload("res://game/augments.gd")
const Illustrations = preload("res://ui/augment_art.gd")
const Ink = preload("res://ui/ink.gd")
const Art = preload("res://ui/art.gd")
const Phone = preload("res://ui/phone.gd")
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
	return _card_rows(false)

func inspect_cards(board: Control) -> void:
	Phone.close_dialog(board)
	var dim := ColorRect.new()
	dim.name = "PhoneDialog"
	dim.position = Phone.screen.position
	dim.size = Phone.screen.size
	dim.color = Color("#020f14e8")
	board.add_child(dim)
	var pane := Control.new()
	pane.position = Vector2(228,58)-dim.position
	pane.size = Vector2(984,784)
	dim.add_child(pane)
	pane.draw.connect(func():
		Ink.panel(pane,Rect2(Vector2.ZERO,pane.size),Ink.INK,Ink.GOLD)
		Art.label(pane,font,Vector2(41,79),accessibility_name,36,Ink.GOLD,695))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.position = Vector2(35,130)
	scroll.size = Vector2(914,615)
	scroll.add_child(_card_rows(true))
	pane.add_child(scroll)
	var close := Button.new()
	close.text = "返回牌桌"
	close.position = Vector2(753,29)
	close.size = Vector2(195,78)
	close.pressed.connect(Phone.close_dialog.bind(board))
	pane.add_child(close)

func _card_rows(mobile: bool) -> Control:
	if not cards_available:
		return _label("服务端未提供该玩家的海克斯选择",26 if mobile else 16,Art.IVORY)
	var slots := VBoxContainer.new()
	slots.add_theme_constant_override("separation",15 if mobile else 6)
	var width := 892 if mobile else SLOT_WIDTH
	for i in range(3):
		var slot := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(4)
		style.set_border_width_all(1)
		style.set_content_margin_all(SLOT_PADDING)
		style.bg_color = Ink.SHADE
		style.border_color = Ink.LINE
		slot.add_theme_stylebox_override("panel",style)
		slot.custom_minimum_size = Vector2(width,145 if mobile else 96)
		slots.add_child(slot)
		if i >= cards.size() or not Cards.CARDS.has(cards[i]):
			if mobile:
				slot.add_child(_label("第 %d 局选取" % (i+1),25,Art.DIM))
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
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		icon.texture = Illustrations.icon(card)
		icon.custom_minimum_size = Vector2(84,56) if mobile else Vector2(60,40)
		icon.expand_mode = EXPAND_IGNORE_SIZE
		icon.stretch_mode = STRETCH_KEEP_ASPECT_CENTERED
		header.add_child(icon)
		header.add_child(_label(Cards.CARDS[card].title,29 if mobile else 18,Cards.CARDS[card].color))
		var rule := _label(Art.keep_units(Cards.rule(card)),26 if mobile else 16,Art.IVORY)
		# PopupPanel measures the label before its containers run their first layout.
		rule.size.x = width - 2 * SLOT_PADDING
		rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(rule)
		if progress.has(card):
			var detail := _label(Art.keep_units(progress[card]),24 if mobile else 15,Art.GOLD)
			detail.size.x = width - 2 * SLOT_PADDING
			detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			column.add_child(detail)
	return slots

func _label(value: String, pt: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_override("font",font)
	label.add_theme_font_size_override("font_size",pt)
	label.add_theme_color_override("font_color",color)
	return label
