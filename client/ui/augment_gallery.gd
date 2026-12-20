extends "res://ui/menu_style.gd"

signal closed

const Cards = preload("res://game/augments.gd")
const Choice = preload("res://ui/augment_choice.gd")
const COLUMNS := 5
const PER_PAGE := COLUMNS * 3
const TILE := Vector2(244,196)
const STEP := Vector2(260,210)

class Thumbnail extends Button:
	var card_id: int
	var brush: Font
	var illustration: Texture2D

	func _ready() -> void:
		illustration = Choice.Illustrations.icon(card_id)
		var data: Dictionary = Cards.CARDS[card_id]
		accessibility_name = data.title + " · " + Choice.RANK[data.tier]
		accessibility_description = data.rule
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		for state in ["normal","hover","pressed","focus","hover_pressed"]:
			add_theme_stylebox_override(state,StyleBoxEmpty.new())

	func _draw() -> void:
		var data: Dictionary = Cards.CARDS[card_id]
		var tint: Color = Choice.TINTS[data.tier]
		var base: Color = Choice.BASE[data.tier]
		var hot := is_hovered() or has_focus()
		var frame := Rect2(Vector2.ZERO,size)
		draw_rect(frame.grow(3),Color(tint,0.36) if hot else Color("#020e1180"))
		draw_rect(frame,base)
		draw_rect(frame,Ink.PAPER if hot else tint,false,2 if hot else 1.5,true)
		# Keep the 3:2 illustration clear, including details in its corners.
		var scene := Rect2(5,5,size.x-10,size.y-41)
		Choice.Illustrations.paint(self,illustration,scene)
		var tag := Rect2(5,scene.end.y,56,size.y-scene.end.y)
		Art.centered(self,get_theme_default_font(),tag,Choice.RANK[data.tier],20,tint)
		draw_line(Vector2(tag.end.x,tag.position.y+8),tag.end-Vector2(0,8),Color(tint,0.5),1,true)
		var title := Rect2(tag.end.x+5,tag.position.y,size.x-tag.end.x-10,tag.size.y)
		var pt := mini(28,int(title.size.x / data.title.length()))
		Art.centered(self,brush,title,data.title,pt,Ink.PAPER)

var overview := Control.new()
var search := preload("res://ui/augment_search.gd").new()
var filters: Array[Button] = []
var entries := Control.new()
var previous: Button
var next: Button
var page := 0
var category := 0
var ids := []
var detail := Control.new()
var shade := ColorRect.new()
var preview: Choice
var caption: Label
var previous_card: Button
var next_card: Button
var viewing := -1
var nearby := PageArt.new()

func _ready() -> void:
	super()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overview)
	add_child(nearby)
	var tabs := ["全部"] + Choice.RANK + ["扩展"]
	for i in range(tabs.size()):
		var tab := button(overview,tabs[i],_filter.bind(i))
		place(tab,384+138*i,25,124,72)
		tab.add_theme_color_override("font_disabled_color",Ink.INK)
		tab.add_theme_stylebox_override("disabled",Ink.skin("normal",true))
		filters.append(tab)
	place(button(overview,"返回菜单",_close),1178,25,184,72)
	previous = button(overview,"上一页",_turn.bind(-1))
	next = button(overview,"下一页",_turn.bind(1))
	place(previous,413,783,180,76)
	place(next,847,783,180,76)
	search.setup(font,Rect2(80,783,300,76))
	search.text_changed.connect(func(_value): _filter(category))
	overview.add_child(search)
	overview.add_child(entries)
	_filter(0)
	_setup_detail()
	layout_phone()

func _setup_detail() -> void:
	detail.hide()
	add_child(detail)
	shade.color = Color("#021216e6")
	shade.gui_input.connect(_backdrop_input)
	detail.add_child(shade)
	previous_card = button(detail,"上一张",_turn.bind(-1))
	next_card = button(detail,"下一张",_turn.bind(1))
	place(previous_card,220,384,180,80)
	place(next_card,1040,384,180,80)
	place(button(detail,"返回图鉴",_close),1178,25,184,72)
	caption = label(detail,"",25,Ink.PAPER)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.clip_text = true
	place(caption,80,805,1280,62)

func layout_phone() -> void:
	var area := Phone.screen if Phone.active else Rect2(Vector2.ZERO,Phone.BASE)
	shade.position = area.position
	shade.size = area.size
	queue_redraw()

func _filter(value: int) -> void:
	category = value
	ids = search.results(category-1 if category in [1,2,3] else -1,category==4)
	for i in filters.size():
		filters[i].disabled = category == i
	_show_page(0)

func _show_page(index: int) -> void:
	var direction := -1 if index < page else 1
	page = index
	previous.disabled = page == 0
	next.disabled = (page+1)*PER_PAGE >= ids.size()
	for old in entries.get_children():
		entries.remove_child(old)
		old.queue_free()
	var visible_ids := ids.slice(page*PER_PAGE,(page+1)*PER_PAGE)
	var rows := ceili(float(visible_ids.size())/COLUMNS)
	var columns := ceili(float(visible_ids.size())/maxi(1,rows))
	var origin := Vector2(720,442) - TILE/2
	for i in visible_ids.size():
		var card := Thumbnail.new()
		card.card_id = visible_ids[i]
		card.brush = heading
		card.size = TILE
		var row := i/columns
		var in_row := mini(columns,visible_ids.size()-row*columns)
		card.position = origin + Vector2(i%columns-(in_row-1)/2.0,row-(rows-1)/2.0)*STEP
		card.pressed.connect(_view.bind(page*PER_PAGE+i))
		entries.add_child(card)
	var first := (page+direction)*PER_PAGE
	nearby.prepare(ids.slice(first,first+PER_PAGE) if first>=0 else [])
	queue_redraw()

# A filter can scatter 15 cards over as many sheets. Read at most five
# built-in sheets ahead, one at a time, for the first or adjacent page.
class PageArt extends Node:
	var sheets: Array[Texture2D] = []
	var upcoming: Array[String] = []
	var loading := ""

	func prepare(ids: Array) -> void:
		sheets.clear()
		upcoming.clear()
		for id in ids:
			var source: String = Cards.CARDS[id].icon
			if Cards.Catalog.valid_ink(source):
				var path := Choice.Illustrations.sheet_path(int(source.trim_prefix("ink:")))
				if not upcoming.has(path):
					upcoming.append(path)
				if upcoming.size()==5:
					break
		set_process(not loading.is_empty() or not upcoming.is_empty())

	func _process(_delta: float) -> void:
		if not loading.is_empty():
			if ResourceLoader.load_threaded_get_status(loading)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				return
			var texture := ResourceLoader.load_threaded_get(loading) as Texture2D
			if texture and upcoming.has(loading):
				sheets.append(texture)
			upcoming.erase(loading)
			loading = ""
		if upcoming.is_empty():
			set_process(false)
		elif ResourceLoader.load_threaded_request(upcoming[0])==OK:
			loading = upcoming[0]
		else:
			upcoming.pop_front()

	func _exit_tree() -> void:
		# Balance the outstanding request even if Back is pressed mid-load.
		if not loading.is_empty():
			ResourceLoader.load_threaded_get(loading)
			loading = ""

func _view(index: int) -> void:
	if index < 0 or index >= ids.size():
		return
	viewing = index
	var id: int = ids[index]
	var data: Dictionary = Cards.CARDS[id]
	if preview == null:
		preview = Choice.new()
		preview.card_id = id
		preview.font = font
		preview.disabled = true
		preview.focus_mode = Control.FOCUS_NONE
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		preview.resting_scale = Vector2.ONE*1.4
		preview.position = Vector2(720,424)-Choice.FACE_SIZE/2
		detail.add_child(preview)
	else:
		preview.card_id = id
		preview.present(data,Choice.Illustrations.icon(id))
	previous_card.disabled = index == 0
	next_card.disabled = index == ids.size()-1
	caption.text = "%d   /   %d" % [index+1,ids.size()]
	if id in Cards.official_ids:
		caption.text += "     #%d" % id
	else:
		var pack: Dictionary = Cards.packs[data.key.get_slice(":",0)]
		caption.text += "     %s  ·  %s" % [pack.name,pack.version]
	var pt := 25
	while pt > 16 and font.get_string_size(caption.text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x > caption.size.x:
		pt -= 1
	caption.add_theme_font_size_override("font_size",pt)
	if not detail.visible:
		overview.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
		detail.show()
		queue_redraw()

func _turn(delta: int) -> void:
	if detail.visible:
		_view(viewing+delta)
	elif page+delta >= 0 and (page+delta)*PER_PAGE < ids.size():
		_show_page(page+delta)

func _backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		shade.accept_event()
		_close()

func _draw() -> void:
	var area := shade.get_rect()
	draw_texture_rect(Ink.LAKE,area,false,Color(0.50,0.70,0.74))
	draw_rect(area,Color("#03191fd4"))
	if detail.visible:
		return
	Art.centered(self,heading,Rect2(50,20,280,82),"海克斯图鉴",45,Ink.PAPER)
	Ink.rule(self,Vector2(720,115),642,Ink.LINE)
	if ids.is_empty():
		var message := "尚未加载扩展卡" if category==4 and search.text.is_empty() else "没有匹配的海克斯"
		Art.centered(self,font,Rect2(170,380,1100,90),message,32,Ink.PAPER)
	if category == 4 and not Cards.errors.is_empty():
		var issue := "跳过 %d 个扩展  ·  %s" % [Cards.errors.size(),Cards.errors[0]]
		Art.centered(self,font,Rect2(110,862,1220,36),issue.left(64),18,Ink.GOLD)
	var pages := maxi(1,ceili(float(ids.size())/PER_PAGE))
	Art.centered(self,font,Rect2(593,783,254,76),"%d   /   %d" % [page+1,pages],29,Ink.PAPER)
	Art.centered(self,font,Rect2(1050,783,325,76),"共 %d 张" % ids.size(),25,Ink.JADE)

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey and event.pressed and not event.echo):
		return
	if search.has_focus():
		if event.keycode == KEY_ESCAPE:
			search.release_focus()
			get_viewport().set_input_as_handled()
		return
	match event.keycode:
		KEY_ESCAPE: _close()
		KEY_LEFT: _turn(-1)
		KEY_RIGHT: _turn(1)
		_: return
	get_viewport().set_input_as_handled()

func _close() -> void:
	if detail.visible:
		detail.hide()
		overview.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
		if viewing/PER_PAGE != page:
			_show_page(viewing/PER_PAGE)
		entries.get_child(viewing%PER_PAGE).grab_focus()
		viewing = -1
		queue_redraw()
		return
	hide()
	closed.emit()
	queue_free()
