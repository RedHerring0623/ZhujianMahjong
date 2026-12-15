extends HBoxContainer

signal used(source: int, target: int)
signal selecting
signal choose

const Ink = preload("res://ui/ink.gd")
const Phone = preload("res://ui/phone.gd")
const Cards = preload("res://game/augments.gd")
const Item = preload("res://game/augments/item.gd")
const Illustrations = preload("res://ui/augment_art.gd")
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
	if Phone.active:
		title.hide()
		grow_horizontal = Control.GROW_DIRECTION_BEGIN
		position = Vector2(1390+Phone.extra,109)
		size = Vector2(0,74)
		add_theme_constant_override("separation",12)
		suits.add_theme_constant_override("separation",9)
		prompt.add_theme_font_size_override("font_size",26)
	add_child(prompt)
	add_child(suits)
	var labels: Array = Item.TARGETS[Cards.item_kind(card)]
	for i in labels.size():
		var choice := Button.new()
		for state in ["normal","hover","pressed","focus"]:
			choice.add_theme_stylebox_override(state,Ink.skin(state))
		choice.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		choice.text = labels[i]
		if Phone.active:
			choice.custom_minimum_size = Vector2(79,74)
			choice.add_theme_font_size_override("font_size",27)
		choice.pressed.connect(func(): used.emit(source, i))
		suits.add_child(choice)
	suits.hide()
	for state in ["normal","hover","pressed","focus","disabled"]:
		toggle.add_theme_stylebox_override(state,Ink.skin(state))
	toggle.add_theme_color_override("font_color",Ink.PAPER)
	toggle.add_theme_color_override("font_disabled_color",Color("#96ada9"))
	toggle.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	toggle.icon = Illustrations.icon(card)
	toggle.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	toggle.expand_icon = true
	toggle.custom_minimum_size = Vector2(158, 40)
	toggle.disabled = not can_use
	if Phone.active:
		toggle.custom_minimum_size = Vector2(206,74)
		toggle.add_theme_font_size_override("font_size",25)
	else:
		toggle.tooltip_text = Cards.rule(card)
	toggle.text = Cards.ITEMS[card]
	if wait_count != 0:
		if wait_count == -2:
			toggle.text += " · 条件未满足"
		else:
			toggle.text += " · 已用" if wait_count < 0 else " · 还需出%d张" % wait_count
		toggle.disabled = true
	toggle.pressed.connect(_toggle)
	add_child(toggle)

func _draw() -> void:
	if Phone.active and active:
		Ink.panel(self,Rect2(Vector2.ZERO,size).grow(8),Ink.INK,Ink.GOLD)

func _toggle() -> void:
	if Cards.item_kind(card)=="choice":
		selecting.emit()
		choose.emit()
		return
	active = not active
	source = -1
	suits.hide()
	toggle.text = "取消" if active else Cards.ITEMS[card]
	prompt.text = "选择要改变的手牌" if active else ""
	if Phone.active:
		# Temporarily replace the other actions, leaving revealed hands in view.
		position.y = 641 if active else 109
		var row := get_parent().get_node_or_null("Actions")
		if row != null:
			row.visible = not active
		if active:
			selecting.emit()
	queue_redraw()

func select_tile(index: int, face: int, wildcard: int, river := []) -> void:
	var kind := Cards.item_kind(card)
	var error := Item.source_error(kind,face,wildcard,Item.last(river))
	if not error.is_empty():
		if kind != "copy":
			source = -1
			suits.hide()
		prompt.text = error
		return
	if kind in ["wildcard","echo"]:
		used.emit(index, -1)
	elif kind == "copy" and source >= 0:
		if index != source:
			used.emit(source, index)
		else:
			prompt.text = "请选择另一张手牌作为复制目标"
	else:
		source = index
		suits.visible = suits.get_child_count() > 0
		if kind in ["shift","resuit"]:
			var any := false
			for i in suits.get_child_count():
				var valid := Item.transform(kind,face,i,wildcard) >= 0
				suits.get_child(i).disabled = not valid
				any = any or valid
			prompt.text = ("调整点数" if kind=="shift" else "选择新花色") if any else "请换一张手牌"
		else:
			prompt.text = "选择目标类别" if suits.visible else "选择要复制的另一张手牌"
