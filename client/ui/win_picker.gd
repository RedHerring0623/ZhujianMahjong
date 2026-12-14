extends Control

signal selection_changed(available: bool)

const Ink = preload("res://ui/ink.gd")
const Art = preload("res://ui/art.gd")
const Tiles = preload("res://game/tiles.gd")
const Phone = preload("res://ui/phone.gd")
const PAPER := Color("#f0ebd9")

var options: Array
var wildcard: int
var winning_tile: int
var method: String
var font: Font
var heading: Font
var selected := 0
var list := ItemList.new()
var details := RichTextLabel.new()
var titles := PackedStringArray()
var searchable := PackedStringArray()
var visible_indices := PackedInt32Array()

static func cancel_rect() -> Rect2:
	return Rect2(820+Phone.extra,735,219,83) if Phone.active else Rect2(848,698,169,52)

static func confirm_rect() -> Rect2:
	return Rect2(1060+Phone.extra,735,279,83) if Phone.active else Rect2(1033,698,225,52)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var search := LineEdit.new()
	search.position = Vector2(98-Phone.extra,197) if Phone.active else Vector2(160,240)
	search.size = Vector2(472+Phone.extra,76) if Phone.active else Vector2(362,42)
	search.placeholder_text = "查找番种、替代牌或番数"
	search.clear_button_enabled = true
	search.add_theme_font_override("font", font)
	search.add_theme_font_size_override("font_size",25 if Phone.active else 17)
	search.add_theme_stylebox_override("normal", _skin(Ink.SHADE))
	search.add_theme_stylebox_override("focus", Ink.skin("focus"))
	search.add_theme_color_override("font_color", Ink.PAPER)
	search.add_theme_color_override("font_placeholder_color", Art.DIM)
	search.text_changed.connect(_filter)
	if Phone.active:
		search.text_submitted.connect(func(_text):
			search.release_focus()
			if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
				DisplayServer.virtual_keyboard_hide())
	add_child(search)
	list.position = Vector2(98-Phone.extra,293) if Phone.active else Vector2(160,294)
	list.size = Vector2(472+Phone.extra,525) if Phone.active else Vector2(362,371)
	if Phone.active:
		list.fixed_column_width = int(list.size.x-45)
		list.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	list.add_theme_font_override("font", font)
	list.add_theme_font_size_override("font_size",26 if Phone.active else 18)
	list.add_theme_constant_override("v_separation",36 if Phone.active else 12)
	list.add_theme_color_override("font_color", PAPER)
	list.add_theme_stylebox_override("panel", _skin(Ink.SHADE))
	list.add_theme_stylebox_override("focus", Ink.skin("focus"))
	list.add_theme_color_override("font_selected_color", Ink.PAPER)
	for state in ["selected", "selected_focus"]:
		list.add_theme_stylebox_override(state, _skin(Color("#23605a")))
	add_child(list)
	for score in options:
		var title := "%d 番　%s" % [score.fan, score.details.keys()[0]]
		if score.has("winning_face"):
			title = Tiles.title(score.winning_face) + "　" + title
		if not score.substitutions.is_empty():
			title += "　作" + _names(score.substitutions)
		if score.groups.size() == 5 and score.groups[-1].size() == 2:
			title += "　将" + Tiles.title(score.groups[-1][0])
		titles.append(title)
		searchable.append(title + " " + " ".join(score.patterns))
	list.item_selected.connect(_select)
	details.position = Vector2(648,483) if Phone.active else Vector2(570,502)
	details.size = Vector2(690+Phone.extra,218) if Phone.active else Vector2(690,152)
	details.add_theme_font_override("normal_font", font)
	details.add_theme_font_size_override("normal_font_size",26 if Phone.active else 18)
	details.add_theme_color_override("default_color", PAPER)
	details.add_theme_constant_override("line_separation", 8)
	add_child(details)
	_filter("")
	list.grab_focus()

func _skin(color: Color) -> StyleBoxFlat:
	var skin := StyleBoxFlat.new()
	skin.bg_color = color
	skin.set_corner_radius_all(4)
	skin.set_border_width_all(1)
	skin.border_color = Ink.LINE
	skin.content_margin_left = 12
	skin.content_margin_top = 8
	skin.content_margin_right = 10
	skin.content_margin_bottom = 8
	return skin

func _names(tiles: PackedInt32Array) -> String:
	var names := PackedStringArray()
	for tile in tiles:
		names.append(Tiles.title(tile))
	return "、".join(names)

func _filter(query: String) -> void:
	list.clear()
	visible_indices.clear()
	var terms := query.strip_edges().split(" ", false)
	for i in range(options.size()):
		var matches := true
		for term in terms:
			if not searchable[i].contains(term):
				matches = false
				break
		if matches:
			visible_indices.append(i)
			var row := list.add_item(titles[i])
			if Phone.active:
				list.set_item_tooltip_enabled(row,false)
			else:
				list.set_item_tooltip(row,titles[i])
	if visible_indices.is_empty():
		selected = -1
		details.text = ""
		selection_changed.emit(false)
		queue_redraw()
		return
	var row := maxi(visible_indices.find(selected), 0)
	list.select(row)
	list.ensure_current_is_visible()
	_select(row)

func _select(row: int) -> void:
	selected = visible_indices[row]
	selection_changed.emit(true)
	var lines := PackedStringArray()
	for pattern in options[selected].patterns:
		lines.append(pattern + " 番")
	if Phone.active:
		var grouped := PackedStringArray()
		var row_text := ""
		for entry in lines:
			var joined := entry if row_text.is_empty() else row_text+"　 /　"+entry
			if not row_text.is_empty() and font.get_string_size(joined,HORIZONTAL_ALIGNMENT_LEFT,-1,26).x > details.size.x-28:
				grouped.append(row_text)
				row_text = entry
			else:
				row_text = joined
		grouped.append(row_text)
		details.text = "\n".join(grouped)
	else:
		details.text = "　 /　".join(lines)
	details.scroll_to_line(0)
	queue_redraw()

func _draw() -> void:
	draw_rect(Phone.screen,Color(0.02,0.06,0.05,0.85))
	var winning_face: int = options[selected].get("winning_face", winning_tile) if selected >= 0 else winning_tile
	if Phone.active:
		_draw_phone(winning_face)
		return
	Ink.panel(self,Rect2(124,116,1192,668),Ink.INK,Ink.GOLD)
	draw_texture_rect(Ink.LAKE,Rect2(132,124,1176,652),false,Color(0.74,0.82,0.82,0.28))
	Ink.stroke(self,Rect2(139,132,390,74))
	Art.label(self, heading, Vector2(160,184), "选择胡牌牌型", 38, PAPER)
	Art.label(self, font, Vector2(160,221), "%s%s　·　共 %d 种和法" % [method, Tiles.title(winning_face), options.size()], 18, Art.DIM)
	draw_line(Vector2(546,240),Vector2(546,665),Ink.LINE,1)
	Ink.diamond(self,Vector2(546,240),3.5,Ink.GOLD)
	Ink.diamond(self,Vector2(546,665),3.5,Ink.GOLD)
	Ink.rule(self,Vector2(914,302),343,Ink.LINE)
	if selected < 0:
		Art.label(self, font, Vector2(570,283), "没有匹配的和法", 22, Art.DIM)
		return
	var score: Dictionary = options[selected]
	Art.label(self, heading, Vector2(570,283), score.details.keys()[0], 30, PAPER)
	Art.label(self, font, Vector2(1008,284), "%d 番" % score.fan, 30, Art.GOLD, 248, HORIZONTAL_ALIGNMENT_RIGHT)
	_draw_groups(score.groups,Vector2(570,317),686,39)
	var assignment := "癞子%s作　%s" % [Tiles.title(wildcard), _names(score.substitutions)]
	if score.has("spare"):
		Art.label(self, font, Vector2(940,453), "另置" + Tiles.title(score.spare), 17, Art.DIM)
	if not score.substitutions.is_empty():
		Art.label(self, font, Vector2(570,421), assignment, 20, PAPER)
	if winning_face == wildcard:
		Art.label(self, font, Vector2(570,453), "和牌张作" + Tiles.title(score.win_as), 17, Art.DIM)
	Art.label(self, font, Vector2(570,488), "番种明细", 18, Art.GOLD)

func _draw_groups(groups: Array, origin: Vector2, width: float, max_face: float) -> void:
	var count := 0
	for group in groups:
		count += group.size()
	var w := minf(max_face,floorf((width-9*(groups.size()-1))/maxi(1,count))-1)
	var x := origin.x
	for group in groups:
		for face in group:
			Art.face(self,Rect2(x,origin.y,w,w*1.40),face)
			x += w + 1
		x += 9

func _draw_phone(winning_face: int) -> void:
	var panel := Rect2(50-Phone.extra,96,1340+Phone.extra*2,764)
	Ink.panel(self,panel,Ink.INK,Ink.GOLD)
	draw_texture_rect(Ink.LAKE,panel.grow(-8),false,Color(0.74,0.82,0.82,0.21))
	Art.label(self,heading,Vector2(98-Phone.extra,164),"选择胡牌牌型",39,PAPER)
	Art.label(self,font,Vector2(648,162),"%s%s　·　共 %d 种和法" % [method,Tiles.title(winning_face),options.size()],25,Art.DIM)
	draw_line(Vector2(608,133),Vector2(608,815),Ink.LINE,1)
	if selected < 0:
		Art.label(self,font,Vector2(648,240),"没有匹配的和法",28,Art.DIM)
		return
	var score: Dictionary = options[selected]
	var width := 690+Phone.extra
	Art.label(self,heading,Vector2(648,234),score.details.keys()[0],38,PAPER)
	Art.label(self,font,Vector2(648,234),"%d 番" % score.fan,38,Art.GOLD,width,HORIZONTAL_ALIGNMENT_RIGHT)
	Ink.rule(self,Vector2(648+width/2,257),width/2,Ink.LINE)
	_draw_groups(score.groups,Vector2(648,275),width,59)
	var note := PackedStringArray()
	if not score.substitutions.is_empty():
		note.append("癞子%s作 %s" % [Tiles.title(wildcard),_names(score.substitutions)])
	if winning_face == wildcard:
		note.append("和牌张作"+Tiles.title(score.win_as))
	if score.has("spare"):
		note.append("另置"+Tiles.title(score.spare))
	Art.label(self,font,Vector2(648,407),"　·　".join(note),24,PAPER,width)
	Art.label(self,font,Vector2(648,464),"番种明细",26,Art.GOLD)
