extends Control

signal selection_changed(available: bool)

const Ink = preload("res://ui/ink.gd")
const Art = preload("res://ui/art.gd")
const Tiles = preload("res://game/tiles.gd")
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

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var search := LineEdit.new()
	search.position = Vector2(160, 240)
	search.size = Vector2(362, 42)
	search.placeholder_text = "查找番种、替代牌或番数"
	search.clear_button_enabled = true
	search.add_theme_font_override("font", font)
	search.add_theme_font_size_override("font_size", 17)
	search.add_theme_stylebox_override("normal", _skin(Ink.SHADE))
	search.add_theme_stylebox_override("focus", Ink.skin("focus"))
	search.add_theme_color_override("font_color", Ink.PAPER)
	search.add_theme_color_override("font_placeholder_color", Art.DIM)
	search.text_changed.connect(_filter)
	add_child(search)
	list.position = Vector2(160, 294)
	list.size = Vector2(362, 371)
	list.add_theme_font_override("font", font)
	list.add_theme_font_size_override("font_size", 18)
	list.add_theme_constant_override("v_separation", 12)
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
	details.position = Vector2(570, 502)
	details.size = Vector2(690, 152)
	details.add_theme_font_override("normal_font", font)
	details.add_theme_font_size_override("normal_font_size", 18)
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
			list.set_item_tooltip(row, titles[i])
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
	details.text = "　 /　".join(lines)
	details.scroll_to_line(0)
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.06, 0.05, 0.85))
	Ink.panel(self,Rect2(124,116,1192,668),Ink.INK,Ink.GOLD)
	draw_texture_rect(Ink.LAKE,Rect2(132,124,1176,652),false,Color(0.74,0.82,0.82,0.28))
	Ink.stroke(self,Rect2(139,132,390,74))
	Art.label(self, heading, Vector2(160,184), "选择胡牌牌型", 38, PAPER)
	var winning_face: int = options[selected].get("winning_face", winning_tile) if selected >= 0 else winning_tile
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
	var groups: Array = score.groups
	var count := 0
	for group in groups:
		count += group.size()
	var w := minf(39, floorf((686.0 - 9 * (groups.size() - 1)) / count) - 1)
	var x := 570.0
	for group in groups:
		for face in group:
			Art.face(self, Rect2(x,317,w,w*1.40),face)
			x += w + 1
		x += 9
	var assignment := "癞子%s作　%s" % [Tiles.title(wildcard), _names(score.substitutions)]
	if score.has("spare"):
		Art.label(self, font, Vector2(940,453), "另置" + Tiles.title(score.spare), 17, Art.DIM)
	if not score.substitutions.is_empty():
		Art.label(self, font, Vector2(570,421), assignment, 20, PAPER)
	if winning_face == wildcard:
		Art.label(self, font, Vector2(570,453), "和牌张作" + Tiles.title(score.win_as), 17, Art.DIM)
	Art.label(self, font, Vector2(570,488), "番种明细", 18, Art.GOLD)
