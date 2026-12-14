extends "res://ui/menu_style.gd"

const TITLE := preload("res://assets/ink/title.png")
const MenuEntry = preload("res://ui/menu_entry.gd")

func _ready() -> void:
	super()
	var landscape := Summit.new()
	landscape.show_behind_parent = true
	add_child(landscape)
	_entry("人机对战",MenuEntry.Mode.SOLO,_solo.bind(false))
	_entry("联机对战",MenuEntry.Mode.ONLINE,func(): get_tree().change_scene_to_file("res://online.tscn"))
	_entry("测试海克斯",MenuEntry.Mode.TRIAL,_solo.bind(true))
	_entry("番型鉴赏",MenuEntry.Mode.GALLERY,_gallery)

func _entry(caption: String, mode: MenuEntry.Mode, callback: Callable) -> void:
	var b := MenuEntry.new()
	b.text = caption
	b.mode = mode
	b.add_theme_font_override("font",heading)
	b.pressed.connect(callback)
	add_child(b)
	place(b,134,390+mode*87,385,74)

func _gallery() -> void:
	for child in get_children():
		child.hide()
	var viewer := preload("res://ui/film_gallery.gd").new()
	add_child(viewer)
	viewer.closed.connect(func():
		for child in get_children():
			if child != viewer:
				child.show()
	)

func _solo(testing: bool) -> void:
	get_tree().set_meta("open_hex_test",testing)
	get_tree().change_scene_to_file("res://table.tscn")

func _draw() -> void:
	draw_texture_rect(TITLE,Rect2(69,142,493,163),false)
	var seal := Rect2(564,227,32,56)
	Art.box(self,seal,Ink.CINNABAR,4)
	draw_rect(seal.grow(-3),Color("#f8e0b0"),false,1)
	Art.centered(self,heading,Rect2(564,231,32,24),"竹",21,Ink.PAPER)
	Art.centered(self,heading,Rect2(564,252,32,24),"间",21,Ink.PAPER)
	Ink.rule(self,Vector2(327,343),200,Color("#a6783c"),145)
	Art.centered(self,heading,Rect2(155,319,344,48),"国标麻将 · 海克斯对局",24,Ink.INK)
