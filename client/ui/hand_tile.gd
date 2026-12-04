extends Button

const Art = preload("res://ui/art.gd")
var tile: int
var locked := false
var playable := true
var is_wildcard := false
var recommended := false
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
	if not playable:
		return
	if lift_tween:
		lift_tween.kill()
	var target := 1.0 if is_hovered() or has_focus() else 0.0
	lift_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	lift_tween.tween_property(self, "lift", target, 0.10)

func face_rect() -> Rect2:
	return Rect2(Vector2(0, 7 * (1 - lift)), size - Vector2(0, 15))

func _draw() -> void:
	var raised := playable and (is_hovered() or has_focus())
	var rect := face_rect()
	Art.face(self, rect, tile, raised)
	if raised:
		draw_line(rect.position + Vector2(7, 3), rect.position + Vector2(rect.size.x - 7, 3), Art.GOLD, 2, true)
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
	elif recommended:
		var badge := Rect2(rect.position + Vector2(1,rect.size.y-24), Vector2(rect.size.x-2,21))
		Art.box(self,badge,Color("#51346b"),4)
		Art.centered(self,get_theme_font("font"),badge,"荐打",14,Color.WHITE)
