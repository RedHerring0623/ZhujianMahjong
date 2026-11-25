extends Button

const Art = preload("res://ui/art.gd")
var tile: int
var playable := true
var is_wildcard := false

func _ready() -> void:
	flat = true
	for style in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(style, StyleBoxEmpty.new())
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if playable else Control.CURSOR_ARROW

func _draw() -> void:
	var raised := playable and (is_hovered() or has_focus())
	var rect := Rect2(Vector2(0, 0 if raised else 7), size - Vector2(0, 15))
	Art.face(self, rect, tile, raised)
	if raised:
		draw_line(rect.position + Vector2(7, 3), Vector2(rect.end.x - 7, 3), Art.GOLD, 2, true)
	if is_wildcard:
		Art.wildcard_corner(self, get_theme_font("font"), rect)
