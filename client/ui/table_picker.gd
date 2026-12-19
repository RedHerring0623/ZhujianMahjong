extends "res://ui/menu_style.gd"

signal closed

const Felt = preload("res://ui/table_felt.gd")
const Scenery = preload("res://ui/table_scenery.gd")
const BLURBS := {"lake":"远山 · 飞瀑","rain":"檐雨 · 暖灯","dusk":"芦岸 · 渔火"}
var felt := Felt.new()
var weather := Scenery.new()
var selected := ""
var motion := true
var options := {}
var art := {}
var preview := Rect2()
var back: Button
var confirm: Button
var toggle: Button
var path := Scenery.SETTINGS

func _ready() -> void:
	super()
	name = "TablePicker"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	Scenery.background()
	selected = Scenery.selected
	motion = Scenery.animated
	add_child(weather)
	for id in Scenery.NAMES:
		art[id] = Scenery.texture_for(id)
		var tile := BaseButton.new()
		tile.name = id
		tile.accessibility_name = Scenery.NAMES[id]
		tile.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		tile.pressed.connect(_select.bind(id))
		tile.draw.connect(_card.bind(tile,id))
		tile.focus_entered.connect(tile.queue_redraw)
		tile.focus_exited.connect(tile.queue_redraw)
		tile.mouse_entered.connect(tile.queue_redraw)
		tile.mouse_exited.connect(tile.queue_redraw)
		add_child(tile)
		options[id] = tile
	back = button(self,"返回主菜单",_close)
	toggle = button(self,"",_toggle)
	confirm = button(self,"使用此桌景",_save)
	Ink.primary_button(confirm)
	layout_phone()
	_update()

func layout_phone() -> void:
	var pad := 69-Phone.extra
	var width := 1440-2*pad
	preview = Rect2(pad,119,width,462)
	weather.preview = preview.grow(-7)
	weather.queue_redraw()
	place(back,preview.end.x-213,22,213,73)
	var w := (width-40)/3
	var i := 0
	for tile in options.values():
		place(tile,pad+i*(w+20),605,w,127)
		i += 1
	place(toggle,pad,766,262,80)
	place(confirm,preview.end.x-266,766,266,80)
	queue_redraw()

func _select(id: String) -> void:
	selected = id
	_update()

func _toggle() -> void:
	motion = not motion
	_update()

func _update() -> void:
	weather.configure(selected,motion)
	toggle.text = "桌景动效　"+("开" if motion else "关")
	confirm.disabled = selected==Scenery.selected and motion==Scenery.animated
	confirm.text = "正在使用" if confirm.disabled else ("保存设置" if selected==Scenery.selected else "使用此桌景")
	for id in options:
		options[id].accessibility_description = "选中" if selected==id else ""
		options[id].queue_redraw()
	queue_redraw()

func _save() -> void:
	if Scenery.save(selected,motion,path)==OK:
		_close()
	else:
		Phone.dialog(self,"桌景未保存","请检查本机存储空间或选择其他桌景。",[],"返回")

func _close() -> void:
	if Phone.close_dialog(self):
		return
	hide()
	closed.emit()
	queue_free()

func _unhandled_key_input(event: InputEvent) -> void:
	if Phone.active or not event.pressed or event.echo:
		return
	if event.keycode==KEY_ESCAPE:
		_close()
	elif event.keycode in [KEY_LEFT,KEY_RIGHT] and not has_node("PhoneDialog"):
		var ids := options.keys()
		_select(ids[posmod(ids.find(selected)+(1 if event.keycode==KEY_RIGHT else -1),ids.size())])
	else:
		return
	get_viewport().set_input_as_handled()

func _card(tile: BaseButton, id: String) -> void:
	var active := id==selected
	var hot := tile.is_hovered() or tile.has_focus()
	var color := Ink.GOLD if active else (Ink.PAPER if hot else Ink.LINE)
	Ink.panel(tile,Rect2(Vector2.ZERO,tile.size),Color("#184440") if active or hot else Ink.INK,color)
	var cut := Rect2(14,14,tile.size.x*0.444,99)
	var size: Vector2 = art[id].get_size()
	var w := minf(size.x,size.y*cut.size.x/cut.size.y)
	var right := id!="lake"
	tile.draw_texture_rect_region(art[id],cut,Rect2(size.x-w if right else 0.0,0,w,size.y))
	tile.draw_rect(cut,Color(color,0.6),false,1)
	var middle := Rect2(cut.end.x+4,17,tile.size.x-cut.end.x-15,50)
	Art.centered(tile,heading,middle,Scenery.NAMES[id],34 if Phone.active else 31,Ink.GOLD if active else Ink.PAPER)
	middle.position.y += 47
	Art.centered(tile,font,middle,"当前使用" if id==Scenery.selected else BLURBS[id],23 if Phone.active else 20,Ink.JADE if id==Scenery.selected else Art.DIM)
	if active:
		Ink.diamond(tile,Vector2(tile.size.x/2,0),9,Ink.GOLD)

func _draw() -> void:
	draw_rect(Phone.screen,Ink.SHADE)
	draw_texture_rect(Ink.LAKE,Phone.screen,false,Color(0.55,0.74,0.81,0.29))
	var x := preview.position.x
	Art.label(self,heading,Vector2(x,78),"牌桌场景",46,Ink.PAPER)
	Ink.diamond(self,Vector2(x+215,61),5,Ink.GOLD)
	Art.label(self,font,Vector2(x+239,70),"仅在本机生效",26 if Phone.active else 22,Art.DIM)
	Ink.panel(self,preview,Ink.INK,Ink.GOLD)
	Scenery.paint(self,art[selected],preview.grow(-7))
	draw_texture_rect(felt.table_light,preview.grow(-7),false,Color(0.6,1,1,0.57))
	draw_set_transform(preview.get_center()-Felt.CENTER)
	felt.compass(self,font,47,0,0)
	draw_set_transform(Vector2.ZERO)
	var tiles := [[0,6,15,21,27,28],[1,18,8,32],[2,4,5,9,27],[1,2,24,31]]
	for seat in 4:
		var row: Array = tiles[seat]
		var center: Vector2 = preview.get_center()+Felt.DIRECTIONS[seat]*([151,228,151,228][seat])
		for i in row.size():
			var pos := center+Vector2((i-row.size()*0.5)*43,-27)
			Art.face(self,Rect2(pos,Vector2(39,53)),row[i])
	var hint := "原湖景为静态画面" if selected=="lake" else ("檐下雨滴与灯影" if selected=="rain" else "水面微光与飞絮")
	Art.label(self,font,Vector2(x+292,815),hint,25 if Phone.active else 21,Art.DIM)
