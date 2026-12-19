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
var listening := false
var font: Font

func setup(view: Dictionary, seat: int, face: Font, ready_now: bool, bench: bool) -> void:
	name = "Skill%d"%seat
	font = face
	state = view.techniques[seat]
	if view.has("characters"): hero = int(view.characters[seat])
	var relative := posmod(seat-int(view.seat),4)
	own = not relative
	can_play = own and ready_now and not view.get("technique",{}).get("groups",[]).is_empty()
	disabled = not ready_now
	listening = view.get("listening_seats",[false,false,false,false])[seat]
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	accessibility_name = _title()+" · "+_caption()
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
	return state.name

func _caption() -> String:
	if not own: return state.name if not state.used else Picker.remaining(state)
	if not state.faces.is_empty() or state.has("earned"): return Picker.remaining(state)
	return "%s · %s"%[state.name,"已用" if state.used else ("可用" if can_play else "未就绪")]

func _draw() -> void:
	var hot := (is_hovered() or has_focus()) and not disabled
	var accent := Ink.GOLD if can_play else (Ink.JADE if not state.faces.is_empty() else Ink.LINE)
	Art.box(self,Rect2(Vector2.ZERO,size),Color("#164441") if can_play or hot else Color("#071f23ed"),5,Ink.PAPER if hot else accent)
	var face_size := size.y-10
	if hero:
		Portrait.avatar(self,Rect2(5,5,face_size,face_size),hero)
		Portrait.mark(self,Vector2(face_size-4,face_size-6),state)
	else:
		face_size = 0
	var left := face_size+14
	var right := size.x-10.0
	var count: int = state.faces.size()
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
