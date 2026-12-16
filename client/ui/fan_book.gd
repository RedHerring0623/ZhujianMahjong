extends "res://ui/menu_style.gd"

# Independent overlay: scrolling the guide never rebuilds the underlying turn.
signal closed

const Guide = preload("res://game/fan_guide.gd")
const Examples = preload("res://game/fan_examples.gd")
const BANDS := [1,3,7,13,25,65]
const BAND_NAMES := ["1 – 2 番","4 – 6 番","8 – 12 番","16 – 24 番","32 – 64 番","88 番"]
const TINTS := ["#adc6cd","#80cbb1","#89c9e8","#c2aef1","#edb985","#f0d48d"]

var back_to_rules := false
var on_table := false
var from_rules := false
var catalog := Examples.catalog()
var matches := []
var by_type := false
var section := -1
var scroll := ScrollContainer.new()
var rows := VBoxContainer.new()
var rail := Control.new()
var search := LineEdit.new()
var modes := []
var panel := Rect2()
var close_button: Button
var rules_button: Button
var missing_button: Button
var discovered := {}
var scope := ""
var only_missing := false

# Local games merge settled results and this room's already completed hands.
# Online games use only the current seat's visible history for this match.
func track(names: Array, history := [], seat := 0, local := true) -> void:
	scope = "本地" if local else "本场"
	discovered.clear()
	if local:
		for title in names:
			if Guide.NOTES.has(title): discovered[title] = true
	for hand in history:
		if int(hand.get("winner",-1))!=seat: continue
		var details: Dictionary = hand.get("details",{})
		for title in details:
			if Guide.NOTES.has(title) and details[title]>0: discovered[title] = true

class Entry extends Control:
	var data: Dictionary
	var face_font: Font
	var brush: Font
	var tint: Color
	var note: String
	var earned := false

	func _ready() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		custom_minimum_size.y = 217 if Phone.active else 183
		note = Guide.NOTES[data.name]
		accessibility_name = "%s %d 番，%s" % [data.name,data.value,note]

	func _draw() -> void:
		var w := size.x
		var h := size.y
		Art.box(self,Rect2(1,1,w-2,h-2),Color("#0c2b30"),8,Color(tint,0.34))
		draw_line(Vector2(2,17),Vector2(2,52),tint,3)
		var pt := 33 if Phone.active else 30
		var left := 24.0
		var baseline := 44 if Phone.active else 40
		Art.label(self,brush,Vector2(left,baseline),data.name,pt,Ink.PAPER)
		var after := left+brush.get_string_size(data.name,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x+20
		Art.label(self,face_font,Vector2(after,baseline-2),data.category,22 if Phone.active else 17,Art.DIM)
		if earned:
			var badge := Rect2(after+face_font.get_string_size(data.category,HORIZONTAL_ALIGNMENT_LEFT,-1,22 if Phone.active else 17).x+23,baseline-26,96,32)
			Art.box(self,badge,Color("#134a3f"),6)
			Art.centered(self,face_font,badge,"已胡过",20 if Phone.active else 17,Ink.JADE)
		Art.label(self,brush,Vector2(w-215,baseline),"%d 番" % data.value,pt+3,tint,190,HORIZONTAL_ALIGNMENT_RIGHT)
		var label_pt := 25 if Phone.active else 20
		draw_multiline_string(face_font,Vector2(left,baseline+label_pt+10),note,HORIZONTAL_ALIGNMENT_LEFT,w-2*left,label_pt,2,Color("#e2e9db"),Art.WRAP)
		_tiles(left,w-2*left,h-17)

	func _tiles(left: float, available: float, bottom: float) -> void:
		var sample: Dictionary = data.example
		var total: int = sample.hand.size()+sample.flowers
		for m in sample.melds:
			total += m.tiles.size()
		var groups: int = sample.groups.size()+sample.melds.size()+sample.flowers
		var gap := 12.0
		var step := minf(59 if Phone.active else 51,(available-gap*(groups-1))/total)
		var tile := Vector2(step-2,(step-2)*1.35)
		var x := left
		var y := bottom-tile.y
		for group in sample.melds:
			var start := x
			for face in group.tiles:
				Art.face(self,Rect2(Vector2(x,y),tile),face)
				x += step
			draw_line(Vector2(start,bottom+9),Vector2(x-2,bottom+9),Ink.JADE,3)
			if group.kind=="concealed":
				Art.box(self,Rect2(start-3,y-4,30,29),Ink.INK,4,Ink.JADE)
				Art.centered(self,face_font,Rect2(start-3,y-4,30,29),"暗",19,Ink.JADE)
			x += gap
		var index := 0
		for group in sample.groups:
			for face in group:
				var area := Rect2(Vector2(x,y),tile)
				if index==sample.win:
					area.position.y -= 5
					Art.box(self,area.grow(3),Ink.GOLD,6)
				Art.face(self,area,face)
				if index==sample.win:
					draw_rect(area.grow(1),Color("#ffc257"),false,3,true)
				x += step
				index += 1
			x += gap
		if sample.flowers:
			Art.face(self,Rect2(Vector2(x,y),tile),34)

func _ready() -> void:
	super()
	get_viewport().gui_release_focus()
	name = "FanBook"
	z_index = 20
	mouse_filter = MOUSE_FILTER_STOP
	mouse_force_pass_scroll_events = false
	close_button = button(self,"返回牌桌" if on_table else "返回菜单",_close)
	Ink.primary_button(close_button)
	if from_rules:
		rules_button = button(self,"返回说明",_close.bind(true))
	elif not scope.is_empty():
		missing_button = button(self,"只看未胡",_toggle_missing)
		missing_button.add_theme_font_size_override("font_size",25 if Phone.active else 21)
	for i in 2:
		var tab := button(self,["按番数","按类型"][i],_mode.bind(i==1))
		tab.add_theme_stylebox_override("disabled",Ink.skin("normal",true))
		tab.add_theme_color_override("font_disabled_color",Ink.INK)
		modes.append(tab)
	search.placeholder_text = "搜索番名或条件"
	search.clear_button_enabled = true
	search.max_length = 30
	search.text_changed.connect(_search)
	add_child(search)
	add_child(rail)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = false
	add_child(scroll)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation",13)
	scroll.add_child(rows)
	layout_phone()
	_mode(false)

func layout_phone() -> void:
	position = Phone.screen.position
	size = Phone.screen.size
	panel = Phone.bounds().grow_individual(-30,-22,-30,-22)
	panel.position -= position
	var x := panel.position.x
	var y := panel.position.y
	var edge := panel.end.x
	var top := y+22
	var start := x+290
	var height := 74 if Phone.active else 53
	place(close_button,edge-204,top,172,height)
	if from_rules:
		place(rules_button,edge-384,top,166,height)
	elif missing_button:
		place(missing_button,edge-384,top,166,height)
	for i in 2:
		place(modes[i],start+156*i,top,145,height)
	var input_width := minf(365,edge-424-start-330)
	place(search,start+327,top,input_width,height)
	place(rail,x+30,y+128,232,685)
	place(scroll,start,y+123,panel.size.x-326,panel.size.y-200)
	queue_redraw()

func _mode(value: bool) -> void:
	by_type = value
	modes[0].disabled = not value
	modes[1].disabled = value
	for old in rail.get_children():
		rail.remove_child(old)
		old.queue_free()
	var labels := Examples.GROUPS.keys() if value else BAND_NAMES
	for i in range(-1,labels.size()):
		var items := catalog.filter(func(it): return _in_section(it,i))
		var done := items.filter(func(it): return discovered.has(it.name)).size()
		var count := items.size()
		var title := "全部番型" if i==-1 else str(labels[i])
		var text := "%s（%d）" % [title,count] if scope.is_empty() else "%s　%d/%d"%[title,done,count]
		var tab := button(rail,text,_select.bind(i))
		var pt := 23 if Phone.active else 21
		while pt>17 and font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>209:
			pt -= 1
		tab.add_theme_font_size_override("font_size",pt)
		tab.accessibility_name = text if scope.is_empty() else "%s，%s已胡过 %d 种，共 %d 种"%[title,scope,done,count]
		var color := Ink.JADE if i<0 else Color(TINTS[i])
		tab.add_theme_color_override("font_color",color)
		var active := Ink.skin("normal")
		active.border_color = color
		active.bg_color = Color("#24544e")
		active.set_border_width_all(2)
		tab.add_theme_stylebox_override("disabled",active)
		tab.add_theme_color_override("font_disabled_color",Ink.PAPER)
		place(tab,0,(i+1)*88,232,73)
	_select(-1)

func _in_section(entry: Dictionary, selected: int) -> bool:
	if selected<0:
		return true
	if by_type:
		return entry.category==Examples.GROUPS.keys()[selected]
	return _band(entry.value)==selected

static func _band(value: int) -> int:
	for i in range(BANDS.size()-1,-1,-1):
		if value>=BANDS[i]:
			return i
	return 0

func _select(i: int) -> void:
	# LineEdit.clear() emits text_changed and would return to all sections.
	search.text = ""
	section = i
	_filter("")

func _search(query: String) -> void:
	section = -1
	_filter(query.strip_edges())

func _toggle_missing() -> void:
	only_missing = not only_missing
	missing_button.text = "显示全部" if only_missing else "只看未胡"
	_filter(search.text.strip_edges())

func _filter(query: String) -> void:
	for tab in rail.get_children():
		tab.disabled = tab.get_index()==section+1
	for old in rows.get_children():
		rows.remove_child(old)
		old.queue_free()
	matches.clear()
	var number := query.trim_suffix("番").strip_edges()
	for item in catalog:
		if not _in_section(item,section):
			continue
		if number.is_valid_int():
			if item.value!=int(number): continue
		elif not query.is_empty() and not (query in item.name or query in Guide.NOTES[item.name] or query in item.category):
			continue
		var earned := discovered.has(item.name)
		if earned and only_missing: continue
		matches.append(item)
		var row := Entry.new()
		row.data = item
		row.earned = earned
		row.brush = heading
		row.face_font = font
		row.tint = Color(TINTS[_band(item.value)])
		rows.add_child(row)
	if matches.is_empty():
		label(rows,"目前筛选下没有未胡的番型。" if only_missing else "未找到番型，试试其他关键词。",25,Art.DIM)
	scroll.scroll_vertical = 0
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Ink.SHADE)
	draw_texture_rect(Ink.LAKE,Rect2(Vector2.ZERO,size),false,Color(0.52,0.67,0.70,0.45))
	Ink.panel(self,panel,Color("#071f23f2"),Ink.GOLD)
	var origin := panel.position
	Ink.stroke(self,Rect2(origin+Vector2(14,22),Vector2(266,72)),Color(0.64,0.98,0.92))
	Art.centered(self,heading,Rect2(origin+Vector2(21,23),Vector2(252,70)),"国标番型表",38,Ink.PAPER)
	Ink.rule(self,Vector2(panel.get_center().x,origin.y+108),panel.size.x/2-36,Ink.LINE)
	var line := panel.end.y-48
	draw_line(Vector2(origin.x+276,origin.y+128),Vector2(origin.x+276,line-30),Art.LINE)
	var amount := "共 %d 项" % matches.size()
	if not scope.is_empty():
		amount = "%s已胡 %d/%d"%[scope,discovered.size(),catalog.size()]
	Art.centered(self,font,Rect2(origin.x+24,line-24,240,48),amount,24,Ink.GOLD)
	Art.label(self,font,Vector2(origin.x+299,line+8),"金框为胡牌张　　青线为副露或暗杠　　示例按东圈东家展示",23 if Phone.active else 19,Art.DIM)
	if not scope.is_empty():
		Art.label(self,font,Vector2(panel.end.x-216,line+8),"共 %d 项" % matches.size(),22 if Phone.active else 19,Art.DIM,178,HORIZONTAL_ALIGNMENT_RIGHT)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE,KEY_F1]:
		get_viewport().set_input_as_handled()
		if event.keycode==KEY_ESCAPE and search.has_focus():
			search.release_focus()
		else:
			_close(from_rules and event.keycode==KEY_ESCAPE)

func _close(to_rules := false) -> void:
	if not is_inside_tree():
		return
	get_parent().remove_child(self)
	back_to_rules = to_rules and from_rules
	closed.emit()
	queue_free()
