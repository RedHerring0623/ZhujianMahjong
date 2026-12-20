extends BaseButton

const Portrait = preload("res://ui/character_art.gd")
const Picker = preload("res://ui/technique_picker.gd")
const Phone = preload("res://ui/phone.gd")
const Layout = preload("res://ui/table_layout.gd")
const Art = preload("res://ui/art.gd")
const Ink = preload("res://ui/ink.gd")
var hero := 0
var state: Dictionary
var can_play := false
var own := false
var viewer := 0
var incoming := PackedStringArray()

static func targeted(view: Dictionary, seat: int) -> bool:
	return view.techniques.any(func(info): return int(info.get("target",-1))==seat)
var listening := false
var font: Font

func setup(view: Dictionary, seat: int, face: Font, ready_now: bool, bench: bool) -> void:
	name = "Skill%d"%seat
	font = face
	state = view.techniques[seat]
	viewer = int(view.seat)
	for owner in view.techniques.size():
		var info: Dictionary = view.techniques[owner]
		if int(info.get("target",-1))==seat:
			incoming.append(Picker.direction(owner,viewer)+" "+Picker.Tiles.SUITS[int(info.suit)])
	if view.has("characters"): hero = int(view.characters[seat])
	var relative := posmod(seat-viewer,4)
	own = not relative
	can_play = own and ready_now and not view.get("technique",{}).get("groups",[]).is_empty()
	disabled = not ready_now or state.is_empty()
	listening = view.get("listening_seats",[false,false,false,false])[seat]
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	accessibility_name = _title()+" · "+_caption()
	if not incoming.is_empty(): accessibility_name+="，猜花色 "+ "、".join(incoming)
	accessibility_description = "查看角色与技能"
	if not Phone.active:
		tooltip_text = accessibility_name+"　·　点击"+("发动" if can_play else "查看")
	if own:
		position = Vector2(28-Phone.extra,8) if Phone.active else Vector2(687,9)
		size = Vector2(238,76) if Phone.active else Vector2(251,62)
	elif relative==2:
		# The top hand can spread to 15 exposed faces. A phone bench takes
		# the left corner, leaving a strip between its slots and the river.
		position = Vector2(119,102) if Phone.active else Vector2(263,104)
		size = Vector2(232,76) if Phone.active else Vector2(226,69)
		if Phone.active and bench:
			size = Vector2(214,70)
			position = Vector2(minf(222,Layout.river_slot(2,0,1).position.x-size.x-11),175)
	else:
		var x := 44-Phone.extra if Phone.active else 63.0
		size = Vector2(238,78) if Phone.active else Vector2(231,75)
		position = Vector2(x if relative==3 else 1440-x-size.x,462 if Phone.active else 178)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)

func _title() -> String:
	if hero: return Portrait.Characters.ROSTER[hero].name
	return state.get("name","猜花色")

func _caption() -> String:
	if state.is_empty(): return "下次出牌判定"
	if not own or state.has("target") or state.kind=="predict_suit" and state.used:
		return state.name if not state.used else Picker.remaining(state,viewer)
	if not state.faces.is_empty() or state.has("earned"): return Picker.remaining(state,viewer)
	return "%s · %s"%[state.name,"已用" if state.used else ("可用" if can_play else "未就绪")]

# Hang compact tags on the target's portrait. Several players can choose
# the same target, so identify each owner by direction, even for duplicate roles.
func _tags(width: float) -> void:
	var height := minf(24,(size.y-2)/incoming.size())
	for i in incoming.size():
		var area := Rect2(2,size.y-2-(incoming.size()-i)*height,maxf(73,width+8),height)
		Art.box(self,area,Color("#562c23f5"),3,Ink.GOLD)
		var p := area.position+Vector2(10,height/2)
		draw_arc(p,5,PI,TAU,12,Ink.GOLD,1.6,true)
		draw_line(p-Vector2(6,0),p+Vector2(6,0),Ink.GOLD,1.8,true)
		draw_circle(p+Vector2(0,3),1.7,Ink.GOLD)
		Portrait.line(self,font,Rect2(area.position+Vector2(16,0),area.size-Vector2(16,0)),incoming[i],17,Ink.PAPER,true)

func _draw() -> void:
	var hot := (is_hovered() or has_focus()) and not disabled
	var marked := not incoming.is_empty()
	var accent := Ink.GOLD if can_play or marked else (Ink.JADE if not state.faces.is_empty() or state.has("target") else Ink.LINE)
	Art.box(self,Rect2(Vector2.ZERO,size),Color("#164441") if can_play or hot else Color("#071f23ed"),5,Ink.PAPER if hot else accent)
	var face_size := size.y-10
	if hero:
		Portrait.avatar(self,Rect2(5,5,face_size,face_size),hero)
		Portrait.mark(self,Vector2(face_size-4,face_size-6),state)
	elif marked:
		face_size = 68
	else:
		face_size = 0
	if marked:
		face_size = maxf(65,face_size)
		_tags(face_size)
	var left := face_size+14
	var right := size.x-10.0
	var count: int = state.get("faces",[]).size()
	if count:
		var width := 34 if Phone.active else 30
		for i in count:
			var x := right-(count-i)*width
			Art.face(self,Rect2(x,size.y/2-width*0.65,width-2,width*1.3),int(state.faces[i]))
		right -= count*width+4
	var label := _title()
	if listening and not count: label+=" · 听"
	var pt := 23 if Phone.active else 20
	Portrait.line(self,font,Rect2(left,2,right-left,size.y/2-1),label,pt,Ink.PAPER)
	Portrait.line(self,font,Rect2(left,size.y/2-1,right-left,size.y/2-3),_caption(),pt-1,Ink.GOLD if can_play else (Ink.JADE if count else Art.DIM))
	if can_play:
		Ink.diamond(self,Vector2(size.x-14,15),5,Ink.GOLD)
