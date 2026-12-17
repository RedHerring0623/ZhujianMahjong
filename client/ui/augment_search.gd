extends LineEdit

const Cards = preload("res://game/augments.gd")
const Phone = preload("res://ui/phone.gd")
const Ink = preload("res://ui/ink.gd")
const Art = preload("res://ui/art.gd")

func setup(face_font: Font, box: Rect2) -> void:
	position = box.position
	size = box.size
	placeholder_text = "编号、卡名或效果"
	accessibility_name = "搜索海克斯"
	clear_button_enabled = true
	max_length = 48
	add_theme_font_override("font",face_font)
	add_theme_font_size_override("font_size",26 if Phone.active else 20)
	var field := Ink.skin("normal")
	field.bg_color = Color("#061c21")
	field.border_color = Color("#476761")
	add_theme_stylebox_override("normal",field)
	add_theme_stylebox_override("focus",Ink.skin("focus"))
	add_theme_color_override("font_color",Ink.PAPER)
	add_theme_color_override("font_placeholder_color",Art.DIM)
	add_theme_color_override("caret_color",Ink.GOLD)
	text_submitted.connect(func(_value):
		release_focus()
		if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
			DisplayServer.virtual_keyboard_hide())

func results(tier := -1, extensions_only := false) -> Array:
	var ids := []
	var query := text.strip_edges().replace(" ","").replace("　","").trim_prefix("#")
	var number := query.is_valid_int()
	for id in Cards.CARDS:
		var data: Dictionary = Cards.CARDS[id]
		if tier >= 0 and data.tier != tier: continue
		if extensions_only and data.key.begins_with("official:"): continue
		if number:
			if int(query) != id: continue
		elif not query.is_empty() and data.title.findn(query)<0 and data.rule.replace(" ","").findn(query)<0:
			continue
		ids.append(id)
	return ids
