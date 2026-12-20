extends "res://ui/menu_style.gd"

const TITLE := preload("res://assets/ink/title.png")
const MenuEntry = preload("res://ui/menu_entry.gd")
const Store = preload("res://game/local_store.gd")
const Gallery = preload("res://ui/character_gallery.gd")
const Catalog = preload("res://ui/augment_gallery.gd")
const Voice = preload("res://ui/character_voice.gd")
const Portrait = preload("res://ui/character_art.gd")
var store := Store.new()
var voice := Voice.new()
var character := Portrait.Characters.FIRST_PICK
var character_button := BaseButton.new()
var balance: Label
var history_button: Button
var voice_button: Button
var settings_button: Button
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
	add_child(voice)
	character_button.name = "LocalCharacter"
	character_button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	character_button.pressed.connect(_choose_character)
	character_button.draw.connect(_draw_character)
	character_button.mouse_entered.connect(character_button.queue_redraw)
	character_button.mouse_exited.connect(character_button.queue_redraw)
	character_button.focus_entered.connect(character_button.queue_redraw)
	character_button.focus_exited.connect(character_button.queue_redraw)
	add_child(character_button)
	place(character_button,66,24,332,82)
	balance = label(character_button,"",24,Ink.INK)
	balance.mouse_filter = MOUSE_FILTER_IGNORE
	balance.clip_text = true
	balance.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	place(balance,93,4,234,38)
	history_button = button(self,"本地战绩",_history)
	place(history_button,410,38,145,54)
	voice_button = button(self,"语音试听",_voices)
	voice_button.name = "CharacterVoices"
	place(voice_button,742,38,147,54)
	catalog_button = button(self,"海克斯图鉴",func(): _open(Catalog.new()))
	if Phone.active:
		var first_page := Catalog.PageArt.new()
		catalog_button.add_child(first_page)
		first_page.prepare(Catalog.Cards.CARDS.keys().slice(0,Catalog.PER_PAGE))
	fans_button = button(self,"番型表",_fans)
	place(fans_button,903,38,138,54)
	place(catalog_button,1055,38,165,54)
	settings_button = button(self,"设置",_settings)
	settings_button.name = "SettingsButton"
	settings_button.icon = icon("gear")
	settings_button.add_theme_constant_override("icon_max_width",36 if Phone.active else 29)
	settings_button.add_theme_color_override("icon_normal_color",Ink.GOLD)
	settings_button.tooltip_text = "本地对战与牌桌场景设置"
	place(settings_button,1234,38,146,54)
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
	var start := 18.0-Phone.extra*0.5
	place(character_button,start,4,344,84)
	place(balance,96,0,243,41)
	var x := start+354
	var widths := [163,163,138,190,154]
	var buttons := [history_button,voice_button,fans_button,catalog_button,settings_button]
	var gap := (Phone.bounds().end.x-18-x-808)/4.0
	for i in buttons.size():
		buttons[i].add_theme_font_size_override("font_size",27)
		place(buttons[i],x,7,widths[i],72)
		x += widths[i]+gap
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
	var id := store.preferred_character() if not player.is_empty() else 0
	character_button.disabled = not id
	if id:
		character = id
	character_button.accessibility_name = "切换角色，当前使用"+Portrait.Characters.ROSTER[character].name
	character_button.queue_redraw()
	balance.text = "本地积分暂不可用" if player.is_empty() else "%s　·　本地积分 %d" % [player.id,player.points]
	var pt := 29 if Phone.active else 24
	while pt > 18 and font.get_string_size(balance.text,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x > balance.size.x:
		pt -= 1
	balance.add_theme_font_size_override("font_size",pt)

func _draw_character() -> void:
	var b := character_button
	var hot := b.is_hovered() or b.has_focus()
	var side := b.size.y-8
	var frame := Rect2(4,4,side,side)
	Art.box(b,frame.grow(4),Ink.INK,4,Ink.GOLD if hot else Ink.LINE)
	Portrait.avatar(b,frame,character)
	var x := balance.position.x
	var y := b.size.y-23
	Art.label(b,heading,Vector2(x,y+8),Portrait.Characters.ROSTER[character].name,28 if Phone.active else 24,Ink.INK)
	var center := Vector2(x+(107 if Phone.active else 95),y)
	var ink := Ink.CINNABAR if hot else Color("#215b52")
	for direction: int in [-1,1]:
		var tip := center+Vector2(10,-4)*direction
		var tail := tip-Vector2(20,0)*direction
		b.draw_polyline(PackedVector2Array([tail,tip,tip-Vector2(5,5)*direction]),ink,2,true)
	Art.label(b,font,Vector2(center.x+19,y+8),"切换角色",24 if Phone.active else 20,ink)

func _choose_character() -> void:
	var picker := Gallery.new()
	picker.current = character
	picker.preview.connect(voice.preview)
	picker.closed.connect(voice.stop)
	picker.chosen.connect(func(id: int):
		if store.set_preferred_character(id):
			picker._close()
			voice.say(id,"confirm")
		else:
			voice.stop()
			Phone.dialog(self,"角色未保存",store.error,[],"返回"))
	_open(picker)

func _settings() -> void:
	var settings := preload("res://ui/settings.gd").new()
	settings.store = store
	_open(settings)

func _voices() -> void:
	var viewer := preload("res://ui/voice_gallery.gd").new()
	viewer.role = character
	_open(viewer)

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
	voice.stop()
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
