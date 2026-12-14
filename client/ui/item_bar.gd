extends HBoxContainer

signal used(source: int, target: int)

const Ink = preload("res://ui/ink.gd")
const Cards = preload("res://game/augments.gd")
const CardPanel = preload("res://ui/augment_panel.gd")
var card: int
var active := false
var source := -1
var toggle := Button.new()
var prompt := Label.new()
var suits := HBoxContainer.new()

func configure(id: int, wait_count: int, can_use := true) -> void:
	card = id
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_END
	var title := Label.new()
	title.text = "道具栏"
	title.add_theme_color_override("font_color",Ink.GOLD)
	prompt.add_theme_color_override("font_color",Ink.PAPER)
	add_child(title)
	add_child(prompt)
	add_child(suits)
	for i in range(4):
		var choice := Button.new()
		for state in ["normal","hover","pressed","focus"]:
			choice.add_theme_stylebox_override(state,Ink.skin(state))
		choice.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		choice.text = ["万", "筒", "条", "字"][i]
		choice.pressed.connect(func(): used.emit(source, i))
		suits.add_child(choice)
	suits.hide()
	for state in ["normal","hover","pressed","focus","disabled"]:
		toggle.add_theme_stylebox_override(state,Ink.skin(state))
	toggle.add_theme_color_override("font_color",Ink.PAPER)
	toggle.add_theme_color_override("font_disabled_color",Color("#96ada9"))
	toggle.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	toggle.icon = CardPanel.ICONS[card]
	toggle.expand_icon = true
	toggle.custom_minimum_size = Vector2(158, 40)
	toggle.disabled = not can_use
	toggle.tooltip_text = Cards.rule(card)
	toggle.text = Cards.ITEMS[card]
	if wait_count != 0:
		toggle.text += " · 已用" if wait_count < 0 else " · 还需出%d张" % wait_count
		toggle.disabled = true
	toggle.pressed.connect(_toggle)
	add_child(toggle)

func _toggle() -> void:
	active = not active
	source = -1
	suits.hide()
	toggle.text = "取消" if active else Cards.ITEMS[card]
	prompt.text = "选择要改变的手牌" if active else ""

func select_tile(index: int, face: int, wildcard: int) -> void:
	if card != Cards.Id.CHEF and face == wildcard:
		prompt.text = "请选择非癞子手牌"
		return
	if card == Cards.Id.FORGE:
		used.emit(index, -1)
	elif card == Cards.Id.COPY and source >= 0:
		if index != source:
			used.emit(source, index)
		else:
			prompt.text = "请选择另一张手牌作为复制目标"
	else:
		source = index
		suits.visible = card == Cards.Id.CHEF
		prompt.text = "选择目标类别" if suits.visible else "选择要复制的另一张手牌"
