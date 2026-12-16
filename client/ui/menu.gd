extends "res://ui/menu_style.gd"

const TITLE := preload("res://assets/ink/title.png")
const MenuEntry = preload("res://ui/menu_entry.gd")
const Store = preload("res://game/local_store.gd")
var store := Store.new()
var balance: Label
var history_button: Button
var catalog_button: Button
var fans_button: Button
var version_label: Label
var title_art := Sprite2D.new()
var overlay: Control
var menu_offset := Vector2.ZERO
var stamp := 1.0:
	set(value):
		stamp = value
		queue_redraw()

func _ready() -> void:
	super()
	preload("res://game/augments.gd").load_mods()
	var landscape := Summit.new()
	landscape.show_behind_parent = true
	add_child(landscape)
	_title(landscape)
	balance = label(self,"",24,Ink.INK)
	balance.clip_text = true
	balance.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	place(balance,111,36,300,58)
	history_button = button(self,"本地战绩",_history)
	place(history_button,410,38,135,54)
	catalog_button = button(self,"海克斯图鉴",func(): _open(preload("res://ui/augment_gallery.gd").new()))
	fans_button = button(self,"番型表",_fans)
	place(fans_button,1063,38,138,54)
	place(catalog_button,1215,38,165,54)
	version_label = label(self,ProjectSettings.get_setting("application/config/version"),26 if Phone.active else 21,Ink.PAPER)
	version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	version_label.add_theme_color_override("font_outline_color",Ink.SHADE)
	version_label.add_theme_constant_override("outline_size",5)
	place(version_label,1180,836,200,40)
	_profile()
	_entry("人机对战(标准)",MenuEntry.Mode.SOLO,_solo.bind(false))
	_entry("人机对战(海克斯)",MenuEntry.Mode.HEX,func(): get_tree().change_scene_to_file("res://local_room.tscn"))
	_entry("联机对战",MenuEntry.Mode.ONLINE,func(): get_tree().change_scene_to_file("res://online.tscn"))
	_entry("测试海克斯",MenuEntry.Mode.TRIAL,_solo.bind(true))
	_entry("番型鉴赏",MenuEntry.Mode.GALLERY,_gallery)
	Phone.mount(self,_layout_phone,_back)

func _layout_phone() -> void:
	menu_offset = Vector2(30-Phone.extra*0.43,-55)
	title_art.position = Vector2(69,142)+menu_offset
	place(balance,68+menu_offset.x,7,335,72)
	place(history_button,411+menu_offset.x,7,171,72)
	place(fans_button,Phone.bounds().end.x-449,7,174,72)
	place(catalog_button,Phone.bounds().end.x-260,7,215,72)
	place(version_label,Phone.bounds().end.x-245,836,200,44)
	_profile()
	for entry in get_children():
		if entry is MenuEntry:
			entry.position = Vector2(65,326+entry.mode*106)+Vector2(menu_offset.x,0)
			entry.scale = Vector2.ONE*1.2
	if is_instance_valid(overlay):
		overlay.layout_phone()

func _back() -> void:
	if is_instance_valid(overlay):
		overlay._close()
	else:
		Phone.dialog(self,"退出竹间麻将","要退出游戏吗？",[["退出",get_tree().quit]],"继续游戏")

func _title(landscape: Summit) -> void:
	var title := title_art
	title.texture = TITLE
	title.centered = false
	title.position = Vector2(69,142)
	title.scale = Vector2(493,163)/TITLE.get_size()
	landscape.add_child(title)
	# Returning from a table should neither replay the sound nor hide the title.
	if get_tree().has_meta("title_shown") or DisplayServer.get_name() == "headless":
		return
	get_tree().set_meta("title_shown",true)
	var brush := ShaderMaterial.new()
	brush.shader = preload("res://ui/win_ink.gdshader")
	title.material = brush
	stamp = 0.0
	Ink.cue(landscape,preload("res://assets/audio/title.wav"),-5.0)
	var ink := create_tween()
	ink.tween_method(func(t: float): brush.set_shader_parameter("written",t),0.0,1.0,0.68)
	ink.tween_property(self,"stamp",1.0,0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	ink.tween_callback(func(): title.material = null)

func _entry(caption: String, mode: MenuEntry.Mode, callback: Callable) -> void:
	var b := MenuEntry.new()
	b.text = caption
	b.mode = mode
	b.add_theme_font_override("font",heading)
	b.pressed.connect(callback)
	add_child(b)
	place(b,109,390+mode*87,436,74)

func _profile() -> void:
	var player := store.profile()
	balance.text = "本地积分暂不可用" if player.is_empty() else "%s　·　本地积分 %d" % [player.id,player.points]
	var pt := 29 if Phone.active else 24
	while pt > 18 and font.get_string_size(balance.text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x > balance.size.x:
		pt -= 1
	balance.add_theme_font_size_override("font_size",pt)

func _fans() -> void:
	var book := preload("res://ui/fan_book.gd").new()
	book.track(store.scored_fans())
	_open(book)

func _history() -> void:
	var history := preload("res://ui/local_history.gd").new()
	history.store = store
	_open(history)

func _gallery() -> void:
	_open(preload("res://ui/film_gallery.gd").new())

func _open(viewer: Control) -> void:
	for child in get_children():
		if child is CanvasItem:
			child.hide()
	overlay = viewer
	add_child(viewer)
	viewer.closed.connect(func():
		overlay = null
		_profile()
		for child in get_children():
			if child is CanvasItem and child != viewer:
				child.show()
	)

func _solo(testing: bool) -> void:
	get_tree().set_meta("open_hex_test",testing)
	get_tree().change_scene_to_file("res://table.tscn")

func _draw() -> void:
	draw_set_transform(menu_offset)
	Ink.rule(self,Vector2(327,343),200,Color("#a6783c"),145)
	Art.centered(self,heading,Rect2(155,319,344,48),"国标麻将 · 海克斯对局",24,Ink.INK)
	if stamp <= 0.0:
		return
	var seal := Rect2(564,227,32,56)
	var scale_factor := lerpf(1.5,1.0,stamp)
	draw_set_transform(menu_offset+seal.get_center()*(1.0-scale_factor),0,Vector2.ONE*scale_factor)
	Art.box(self,seal,Color(Ink.CINNABAR,stamp),4)
	draw_rect(seal.grow(-3),Color(Color("#f8e0b0"),stamp),false,1)
	Art.centered(self,heading,Rect2(564,231,32,24),"竹",21,Color(Ink.PAPER,stamp))
	Art.centered(self,heading,Rect2(564,252,32,24),"间",21,Color(Ink.PAPER,stamp))
