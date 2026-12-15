extends Button

const Art = preload("res://ui/art.gd")
const Phone = preload("res://ui/phone.gd")
const Ink = preload("res://ui/ink.gd")
var armed := false:
	set(value):
		armed = value
		_update_lift()
var tile: int
var locked := false
var playable := true
var is_wildcard := false
var recommended := false
var risk_mark := ""
var selection_order := -1
var listen_candidate := false
var listen_selected := false
var lift_tween: Tween
var lift := 0.0:
	set(value):
		lift = value
		queue_redraw()

func _ready() -> void:
	flat = true
	for style in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(style, StyleBoxEmpty.new())
	mouse_entered.connect(_update_lift)
	mouse_exited.connect(_update_lift)
	focus_entered.connect(_update_lift)
	focus_exited.connect(_update_lift)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if playable else Control.CURSOR_ARROW

func _update_lift() -> void:
	if not is_inside_tree():
		return
	if lift_tween:
		lift_tween.kill()
	var raised := armed if Phone.active else (is_hovered() or has_focus())
	var target := 1.0 if playable and raised else 0.0
	lift_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	lift_tween.tween_property(self, "lift", target, 0.10)

func face_rect() -> Rect2:
	return Rect2(Vector2(0,7-lift*(15 if Phone.active else 7)),size-Vector2(0,15))

static func drag_preview(control: Control, face: int, wildcard: int) -> void:
	var preview := new()
	preview.tile = face
	preview.is_wildcard = face == wildcard
	preview.size = Vector2(90,137) if Phone.active else Vector2(56,82)
	if Phone.active:
		var holder := Control.new()
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(preview)
		preview.position = Vector2(-45,-165)
		control.set_drag_preview(holder)
	else:
		control.set_drag_preview(preview)

# Confirm the physical tile, not just its face. Matching locked and free copies
# must never confirm one another. The selection survives unchanged state polls.
func confirm_tap() -> bool:
	if not Phone.active or armed:
		return true
	clear_selection()
	armed = true
	return false

func clear_selection() -> void:
	for other in get_parent().get_children():
		if other.get_script() == get_script() and other.armed:
			other.armed = false

func _draw() -> void:
	var raised := playable and (armed if Phone.active else (is_hovered() or has_focus()))
	var rect := face_rect()
	Art.face(self, rect, tile, raised)
	if raised:
		draw_line(rect.position + Vector2(7, 3), rect.position + Vector2(rect.size.x - 7, 3), Art.GOLD, 2, true)
		if Phone.active:
			draw_rect(rect.grow(2),Color("#ffca63"),false,4,true)
	if is_wildcard:
		Art.wildcard_corner(self, get_theme_font("font"), rect)
	if locked:
		Art.lock_badge(self, get_theme_font("font"), rect)
	if listen_candidate or listen_selected:
		var ink := Color("#ffcd70") if listen_candidate else Color("#86e0c1")
		draw_rect(rect.grow(-1),Color(ink,0.18))
		draw_rect(rect.grow(-2),ink,false,3,true)
		var tag := Rect2(rect.position + Vector2(2,rect.size.y-24),Vector2(rect.size.x-4,21))
		Art.box(self,tag,Color("#244939"),4)
		Art.centered(self,get_theme_font("font"),tag,"已选" if listen_selected else "打出听牌",14,ink)
	elif not risk_mark.is_empty():
		var danger := risk_mark=="险"
		var badge := Rect2(rect.position + Vector2(1,rect.size.y-25),Vector2(rect.size.x-2,23))
		Art.box(self,badge,Color("#a63826") if danger else Color("#175842"),4)
		Art.centered(self,get_theme_font("font"),badge,risk_mark+(" · 荐" if recommended else ""),16,Color.WHITE)
	elif recommended:
		var badge := Rect2(rect.position + Vector2(1,rect.size.y-24), Vector2(rect.size.x-2,21))
		Art.box(self,badge,Color("#51346b"),4)
		Art.centered(self,get_theme_font("font"),badge,"荐打",14,Color.WHITE)
	if selection_order>=0:
		draw_rect(rect.grow(2),Ink.GOLD,false,3)
		var center := rect.position+Vector2(9,7)
		draw_circle(center,16,Ink.INK,true,-1,true)
		draw_circle(center,14,Ink.GOLD,true,-1,true)
		Art.centered(self,get_theme_font("font"),Rect2(center-Vector2(14,14),Vector2(28,28)),str(selection_order+1),19,Ink.INK)
