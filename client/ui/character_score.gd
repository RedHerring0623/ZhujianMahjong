extends Control

const Portrait = preload("res://ui/character_art.gd")
const Ink = preload("res://ui/ink.gd")
const Art = preload("res://ui/art.gd")
const Phone = preload("res://ui/phone.gd")
const Tiles = preload("res://game/tiles.gd")

var heading: Font
var font: Font
var hero := 0
var winner := false
var wind := ""
var nickname := ""
var change := 0
var total := 0
var final_hand := false
var leader := false
var rank_text := ""
var account := ""

func setup(game: Dictionary, seat: int, title: String, balance: String, face: Font, brush: Font) -> void:
	name = "Score%d"%seat
	mouse_filter = MOUSE_FILTER_IGNORE
	heading = brush
	font = face
	var last: Dictionary = game.history.back()
	winner = int(last.winner)==seat
	hero = int(game.characters[seat])
	var dealer := int(game.get("settlement",{}).get("dealer",game.get("dealer",-1)))
	if dealer >= 0:
		wind = Tiles.WINDS[posmod(seat-dealer,4)]
	nickname = title
	change = int(last.delta[seat])
	total = int(game.scores[seat])
	final_hand = game.stage=="finished"
	leader = final_hand and total==int(game.scores.max()) and total!=int(game.scores.min())
	if leader:
		rank_text = "并列第一" if game.scores.count(game.scores[seat])>1 else "总分第一"
	account = balance
	accessibility_name = "%s %s%s，本局 %+d 分，累计 %+d 分 %s %s"%[wind,title," 胡牌" if winner else "",change,total,rank_text,account]

func _draw() -> void:
	var paper := Color("#2d281f") if winner else Ink.INK
	var highlight := leader if final_hand else winner
	var edge := Ink.GOLD if highlight else Ink.LINE
	var middle := size.x/2
	var frame := Rect2(Vector2.ZERO,size)
	Ink.panel(self,frame,paper,edge)
	if winner:
		var center := Vector2(middle,40)
		for r in [119,112,93]:
			var angle := asin(29.0/r)
			draw_arc(center,r,-angle,PI+angle,76,Color(Ink.GOLD,0.17),6.0,true)
		var top := Rect2(7,7,size.x-14,116)
		Portrait.wash(self,top,Color("#d8a05483"),Color(paper,0))
		var image := Portrait.pose(hero,true)
		var width := minf(size.x-16,255)
		var src := Rect2(0,0,image.get_width(),image.get_width()*155.0/width)
		draw_texture_rect_region(image,Rect2(middle-width/2,-25,width,155),src)
		Portrait.wash(self,Rect2(7,62,size.x-14,58),Color(paper,0),paper)
		draw_rect(Rect2(7,120,size.x-14,47),paper)
		var stamp := Rect2(size.x-63,15,48,31)
		if final_hand:
			stamp = Rect2(size.x-100,15,85,31)
		Art.box(self,stamp,Ink.CINNABAR,3)
		Art.centered(self,font,stamp,"末局胡牌" if final_hand else "胡牌",19,Ink.PAPER)
	var point := Vector2(39,38) if winner else Vector2(middle,54)
	if wind:
		var r := 22 if winner else 28
		draw_circle(point,r,Ink.CINNABAR if winner else Ink.SHADE,true,-1,true)
		draw_circle(point,r,Ink.GOLD if winner else Art.DIM,false,1.4,true)
		Art.centered(self,heading,Rect2(point-Vector2(30,30),Vector2(60,60)),wind,27 if winner else 34,Ink.PAPER)
	Portrait.line(self,heading,Rect2(14,91,size.x-28,40),nickname,29 if Phone.active else 27,Ink.PAPER,true)
	Ink.rule(self,Vector2(middle,135),middle-25,Color(edge,0.71))
	var main := total if final_hand else change
	var value := "%+d"%main if main else "0"
	var detail := "末局 %+d 分"%change if final_hand else "本桌累计 %+d 分"%total
	Portrait.line(self,heading,Rect2(12,138,size.x-24,65),value,50,Ink.GOLD if highlight else Ink.PAPER,true)
	var note := Rect2(12,205,size.x-24,36)
	if leader:
		var tag := Rect2(size.x-114,207,94,32)
		note.size.x -= 110
		Art.box(self,tag,Ink.GOLD,3)
		Art.centered(self,font,tag,rank_text,21 if Phone.active else 19,Ink.INK)
	Portrait.line(self,font,note,detail,24 if Phone.active else 21,Art.DIM,true)
	if not account.is_empty():
		Portrait.line(self,font,Rect2(12,242,size.x-24,34),account,23 if Phone.active else 20,Ink.GOLD,true)
