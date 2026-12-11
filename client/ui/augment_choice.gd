extends Button

const Art = preload("res://ui/art.gd")
const Cards = preload("res://game/augments.gd")
const FACE_SIZE := Vector2(352, 520)
const RULE_BOUNDS := Rect2(40, 300, 272, 126)
const FRAME_SCALE := 0.38
const FRAMES := [
	preload("res://assets/augments/frames/silver.webp"),
	preload("res://assets/augments/frames/gold.webp"),
	preload("res://assets/augments/frames/prismatic.webp"),
]
const TINTS := [Color("#d0dbd9"), Color("#efcd82"), Color("#dec9ff")]
const TIERS := ["白银", "黄金", "炫彩"]

var card_id: int
var tier: int
var emblem: Texture2D
var font: Font
var frame := StyleBoxTexture.new()
var highlight := 0.0:
	set(value):
		highlight = value
		queue_redraw()
var sweep := 0.0:
	set(value):
		sweep = value
		queue_redraw()
var rule_size := 19
var motion: Tween

func _ready() -> void:
	size = FACE_SIZE
	pivot_offset = size / 2
	frame.texture = FRAMES[tier]
	frame.set_texture_margin(SIDE_LEFT, 250)
	frame.set_texture_margin(SIDE_RIGHT, 250)
	frame.set_texture_margin(SIDE_TOP, 145)
	frame.set_texture_margin(SIDE_BOTTOM, 145)
	tooltip_text = Cards.CARDS[card_id].title
	accessibility_name = "%s · %s" % [TIERS[tier], tooltip_text]
	accessibility_description = Cards.rule(card_id)
	while rule_size > 15 and font.get_multiline_string_size(accessibility_description, HORIZONTAL_ALIGNMENT_LEFT, RULE_BOUNDS.size.x, rule_size).y > RULE_BOUNDS.size.y:
		rule_size -= 1
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	mouse_entered.connect(_hover)
	mouse_exited.connect(_hover)
	focus_entered.connect(_hover)
	focus_exited.connect(_hover)

func _draw() -> void:
	var tint: Color = TINTS[tier]
	# Rotate the bamboo rails and nine-slice the frame to preserve the corner leaves.
	draw_set_transform(Vector2(size.x, 0), PI / 2, Vector2.ONE * FRAME_SCALE)
	draw_style_box(frame, Rect2(Vector2.ZERO, Vector2(size.y, size.x) / FRAME_SCALE))
	draw_set_transform(Vector2.ZERO)
	Art.centered(self, font, Rect2(0, 35, size.x, 34), TIERS[tier], 18, tint)
	var badge := Rect2(size.x / 2 - 58, 85, 116, 116)
	if highlight > 0.0:
		Art.box(self, badge.grow(4), Color(tint, highlight * 0.16), 12, Color(tint, highlight * 0.72))
	Art.box(self, badge, Color("#102c24"), 9, Color(tint, 0.5))
	draw_texture_rect(emblem, badge.grow(-10), false)
	Art.centered(self, font, Rect2(15, 215, size.x - 30, 51), Cards.CARDS[card_id].title, 30, Art.IVORY)
	draw_line(Vector2(51, 282), Vector2(size.x - 51, 282), Color(tint, 0.45), 1)
	var baseline := RULE_BOUNDS.position + Vector2(0, font.get_ascent(rule_size))
	draw_multiline_string(font, baseline, accessibility_description, HORIZONTAL_ALIGNMENT_LEFT, RULE_BOUNDS.size.x, rule_size, -1, Art.IVORY)
	if sweep > 0.0:
		var x := lerpf(18, size.x - 18, sweep)
		var opacity := sin(PI * sweep)
		for y in [5, size.y - 5]:
			draw_line(Vector2(x - 16, y), Vector2(x + 16, y), Color(tint, opacity), 3, true)
			draw_circle(Vector2(x, y), 4, Color(Color.WHITE, opacity), true, -1, true)

func _animate() -> Tween:
	if motion:
		motion.kill()
	motion = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	return motion

func _hover() -> void:
	if disabled:
		return
	var active := is_hovered() or has_focus()
	_animate()
	motion.tween_property(self, "scale", Vector2.ONE * (1.024 if active else 1.0), 0.14)
	motion.tween_property(self, "highlight", 1.0 if active else 0.0, 0.14)

func confirm_choice(selected: bool) -> void:
	disabled = true
	_animate()
	if selected:
		motion.tween_property(self, "highlight", 1.0, 0.08)
		motion.tween_property(self, "scale", Vector2.ONE * 0.985, 0.08)
		motion.tween_property(self, "scale", Vector2.ONE * 1.035, 0.20).set_delay(0.08)
		motion.tween_property(self, "sweep", 1.0, 0.38)
	else:
		motion.tween_property(self, "modulate", Color(0.67, 0.72, 0.69, 0.6), 0.22)
		motion.tween_property(self, "scale", Vector2.ONE, 0.15)
