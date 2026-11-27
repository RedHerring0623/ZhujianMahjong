extends "res://ui/menu_style.gd"

func _ready() -> void:
	super()
	place(button(self,"人机对战",_solo.bind(false)),783,326,400,72)
	place(button(self,"测试海克斯",_solo.bind(true)),783,420,400,72)
	place(button(self,"联机对战",func(): get_tree().change_scene_to_file("res://online.tscn")),783,514,400,72)

func _solo(testing: bool) -> void:
	get_tree().set_meta("open_hex_test",testing)
	get_tree().change_scene_to_file("res://table.tscn")

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size), Color("#0e241f"))
	Art.box(self,Rect2(98,125,1244,650),Color("#193c33"),24,Art.LINE)
	draw_line(Vector2(698,201),Vector2(698,697),Art.LINE,1)
	Art.label(self,heading,Vector2(187,385),"竹间麻将",86,Art.IVORY)
	Art.label(self,font,Vector2(194,444),"国标麻将   /   海克斯对局",26,Art.GOLD)
	for i in range(4):
		Art.face(self,Rect2(202+i*82,505,66,92),27+i)
	Art.label(self,heading,Vector2(783,266),"开始游戏",40,Art.IVORY)
