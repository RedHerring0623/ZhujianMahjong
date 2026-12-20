extends "res://ui/menu_style.gd"

signal closed

const Store = preload("res://game/local_store.gd")
const TablePicker = preload("res://ui/table_picker.gd")
const Scenery = preload("res://ui/table_scenery.gd")
const PANEL := Rect2(130,62,1180,776)
const ROW_HEIGHT := 150
var store: Store
var panel := Control.new()
var levels := ButtonGroup.new()
var switches := {}
var scenery_button: Button
var picker: TablePicker

func _ready() -> void:
	super()
	name = "Settings"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.position = PANEL.position
	panel.size = PANEL.size
	place(label(panel,"设置",48,Ink.PAPER),62,33,156,72)
	place(button(panel,"返回主菜单",_close),912,31,206,76)
	_row(0,"人机难度","本地标准场和海克斯场共用，续局保留原难度。")
	var current := store.bot_level()
	for level in Store.Round.Difficulty.values():
		var b := button(panel,Store.Round.difficulty_name(level),_set_level.bind(level))
		b.toggle_mode = true
		b.button_group = levels
		b.button_pressed = current==level
		b.add_theme_font_size_override("font_size",28)
		for state in ["pressed","hover_pressed"]:
			b.add_theme_stylebox_override(state,Ink.skin("normal",true))
			b.add_theme_color_override("font_"+state+"_color",Ink.INK)
		b.tooltip_text = "会根据局势选择胡小牌" if level else "通常等到 8 番再胡"
		place(b,838+level*145,172,135,80)
	_option(1,Store.SKILLS,"启用角色技能","仅新开的本地海克斯场生效，五局固定。标准场始终关闭。")
	_option(2,Store.VOICES,"启用角色语音","两种本地对战都可播放台词和报牌，关闭技能也能听到。")
	_row(3,"牌桌场景","预览桌景，调整动效。本机联机对战也使用所选桌景。")
	scenery_button = button(panel,"",_scenery)
	scenery_button.name = "TableScenery"
	scenery_button.icon = icon("play")
	scenery_button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	scenery_button.add_theme_constant_override("icon_max_width",30)
	scenery_button.add_theme_font_size_override("font_size",28)
	place(scenery_button,838,622,280,80)
	_update_scene()
	layout_phone()

func _row(index: int, title: String, detail: String) -> void:
	var top := 137+index*ROW_HEIGHT
	place(label(panel,title,35,Ink.PAPER),64,23+top,600,55)
	place(label(panel,detail,25 if Phone.active else 22,Art.DIM),64,81+top,756,45)

func _option(index: int, key: String, title: String, detail: String) -> void:
	_row(index,title,detail)
	var b := switch_button(panel,store.enabled(key),_toggle.bind(key))
	b.name = key
	b.accessibility_name = title
	b.text = "已开启" if b.button_pressed else "已关闭"
	place(b,838,172+index*ROW_HEIGHT,280,80)
	switches[key] = b

func _toggle(on: bool, key: String) -> void:
	var b: Button = switches[key]
	if not store.set_enabled(key,on):
		b.set_pressed_no_signal(not on)
		Phone.dialog(self,"设置未保存",store.error,[],"返回")
	b.text = "已开启" if b.button_pressed else "已关闭"

func _set_level(level: int) -> void:
	if not store.set_bot_level(level):
		var message := store.error
		levels.get_buttons()[store.bot_level()].button_pressed = true
		Phone.dialog(self,"难度未保存",message,[],"返回")

func _update_scene() -> void:
	Scenery.background()
	scenery_button.text = Scenery.NAMES[Scenery.selected]
	scenery_button.accessibility_name = "牌桌场景，当前使用"+scenery_button.text
	queue_redraw()

func _scenery() -> void:
	panel.hide()
	picker = TablePicker.new()
	picker.closed.connect(func():
		picker = null
		panel.show()
		_update_scene())
	add_child(picker)

func layout_phone() -> void:
	if picker:
		picker.layout_phone()
	queue_redraw()

func _close() -> void:
	if picker:
		picker._close()
		return
	if Phone.close_dialog(self):
		return
	hide()
	closed.emit()
	queue_free()

func _unhandled_key_input(event: InputEvent) -> void:
	if not Phone.active and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_close()

func _draw() -> void:
	Scenery.paint(self,Scenery.background(),Phone.screen)
	draw_rect(Phone.screen,Color("#03141673"))
	Ink.panel(self,PANEL)
	Ink.rule(self,Vector2(720,199),528,Ink.LINE)
	for i in range(1,4):
		var y := 199+i*ROW_HEIGHT
		draw_line(Vector2(194,y),Vector2(1248,y),Color(Art.LINE,0.7))
