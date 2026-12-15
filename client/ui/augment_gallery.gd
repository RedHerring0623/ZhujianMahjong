extends "res://ui/menu_style.gd"

signal closed

const Cards = preload("res://game/augments.gd")
const Choice = preload("res://ui/augment_choice.gd")
const PER_PAGE := 3
var filters: Array[Button] = []
var entries := Control.new()
var previous: Button
var next: Button
var page := 0
var category := 0
var ids := []

func _ready() -> void:
	super()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tabs := ["全部"] + Choice.RANK + ["扩展"]
	for i in range(tabs.size()):
		var tab := button(self,tabs[i],_filter.bind(i))
		place(tab,380+134*i,46,121,73)
		filters.append(tab)
	place(button(self,"返回菜单",_close),1180,46,185,73)
	previous = button(self,"上一页",_turn.bind(-1))
	next = button(self,"下一页",_turn.bind(1))
	place(previous,393,775,180,77)
	place(next,867,775,180,77)
	add_child(entries)
	_filter(0)

func layout_phone() -> void:
	queue_redraw()

func _filter(value: int) -> void:
	category = value
	page = 0
	ids.clear()
	for id in Cards.CARDS:
		var data: Dictionary = Cards.CARDS[id]
		if category == 0 or data.tier == category-1 or (category == 4 and not data.key.begins_with("official:")):
			ids.append(id)
	for i in filters.size():
		filters[i].disabled = category == i
		filters[i].add_theme_color_override("font_disabled_color",Ink.GOLD)
		for state in ["normal","disabled"]:
			filters[i].add_theme_stylebox_override(state,Ink.skin(state,i==category))
	_turn(0)

func _turn(delta: int) -> void:
	page = clampi(page+delta,0,maxi(0,(ids.size()-1)/PER_PAGE))
	previous.disabled = page == 0
	next.disabled = (page+1)*PER_PAGE >= ids.size()
	for old in entries.get_children():
		entries.remove_child(old)
		old.queue_free()
	var visible_ids := ids.slice(page*PER_PAGE,(page+1)*PER_PAGE)
	for i in visible_ids.size():
		var card := Choice.new()
		card.card_id = visible_ids[i]
		card.font = font
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.focus_mode = Control.FOCUS_NONE
		card.disabled = true
		card.position = Vector2(720+(i-(visible_ids.size()-1)/2.0)*416,435)-Choice.FACE_SIZE/2
		entries.add_child(card)
		var key: String = Cards.CARDS[card.card_id].key
		if not key.begins_with("official:"):
			var pack: Dictionary = Cards.packs[key.get_slice(":",0)]
			var source := label(entries,"%s  ·  %s" % [pack.name,pack.version],20,Ink.JADE)
			source.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			source.clip_text = true
			place(source,card.position.x,706,352,36)
	queue_redraw()

func _draw() -> void:
	var area := Phone.screen if Phone.active else Rect2(0,0,1440,900)
	draw_texture_rect(Ink.LAKE,area,false,Color(0.50,0.70,0.74))
	draw_rect(area,Color("#03191fd4"))
	Art.centered(self,heading,Rect2(50,41,280,82),"海克斯图鉴",45,Ink.PAPER)
	Ink.rule(self,Vector2(720,146),638,Ink.LINE)
	if ids.is_empty():
		Art.centered(self,font,Rect2(170,380,1100,90),"尚未加载扩展卡",32,Ink.PAPER)
	if category == 4 and not Cards.errors.is_empty():
		var issue := "跳过 %d 个扩展  ·  %s" % [Cards.errors.size(),Cards.errors[0]]
		Art.centered(self,font,Rect2(110,854,1220,39),issue.left(64),18,Ink.GOLD)
	var pages := maxi(1,ceili(float(ids.size())/PER_PAGE))
	Art.centered(self,font,Rect2(576,770,288,50),"%d   /   %d" % [page+1,pages],29,Ink.PAPER)
	Art.centered(self,font,Rect2(576,814,288,42),"共 %d 张" % ids.size(),21,Ink.JADE)

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_ESCAPE: _close()
		KEY_LEFT: _turn(-1)
		KEY_RIGHT: _turn(1)
		_: return
	get_viewport().set_input_as_handled()

func _close() -> void:
	hide()
	closed.emit()
	queue_free()
