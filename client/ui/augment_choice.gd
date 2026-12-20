extends Button

const Art = preload("res://ui/art.gd")
const Phone = preload("res://ui/phone.gd")
const Cards = preload("res://game/augments.gd")
const FACE_SIZE := Vector2(352, 520)
const Characters = preload("res://game/characters.gd")
var character := 0
const Ink = preload("res://ui/ink.gd")
const RULE_BOUNDS := Rect2(32,296,288,154)
const Illustrations = preload("res://ui/augment_art.gd")
const TINTS := [Color("#c4e1e8"),Color("#f4cd78"),Color("#dcb8ff")]
const RANK := ["白银","黄金","棱彩"]
const BASE := [Color("#102a32"),Color("#25221c"),Color("#211e34")]

static func paint_scene(canvas: CanvasItem, id: int, area: Rect2, margin := 0.0) -> void:
	Illustrations.paint(canvas,Illustrations.icon(id),area,margin)

var card_id: int
var numbered := false
var tier: int
var font: Font
var brush := SystemFont.new()
var highlight := 0.0:
	set(value):
		highlight = value
		queue_redraw()
var sweep := 0.0:
	set(value):
		sweep = value
		queue_redraw()
var rule_text := ""
var rule_size := 19
var motion: Tween
var resting_scale := Vector2.ONE
var illustration: Texture2D

func present(data: Dictionary, image: Texture2D) -> void:
	illustration = image
	tier = data.tier
	accessibility_name = data.title
	rule_size = 21 if Phone.active else 19
	if not Phone.active:
		tooltip_text = accessibility_name
	accessibility_description = data.rule
	rule_text = Art.keep_units(data.rule)
	while rule_size > 15 and font.get_multiline_string_size(rule_text,HORIZONTAL_ALIGNMENT_LEFT,RULE_BOUNDS.size.x,rule_size,-1,Art.WRAP).y > RULE_BOUNDS.size.y:
		rule_size -= 1
	queue_redraw()

func _ready() -> void:
	size = FACE_SIZE
	pivot_offset = size / 2
	scale = resting_scale
	brush.font_names = PackedStringArray(Ink.BRUSH_FONTS)
	present(Cards.CARDS[card_id],Illustrations.icon(card_id))
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	mouse_entered.connect(_hover)
	mouse_exited.connect(_hover)
	focus_entered.connect(_hover)
	focus_exited.connect(_hover)

func _draw() -> void:
	var tint: Color = TINTS[tier]
	var center := size.x/2
	var box := Rect2(Vector2.ZERO,size)
	draw_rect(box.grow(6),Color(tint,highlight*0.18))
	draw_rect(box.grow(2),Color(tint,highlight*0.63))
	Ink.panel(self,box,BASE[tier],tint)
	var picture := Rect2(10,10,size.x-20,222)
	Illustrations.paint(self,illustration,picture,highlight*11)
	if character and Characters.likes(character,Cards.CARDS[card_id]):
		var tag := Rect2(19,18,128,38)
		Art.box(self,tag,Color("#103037f0"),4,Ink.GOLD)
		Art.centered(self,font,tag,Characters.RULES[character].name+"推荐",20,Ink.GOLD)
	var edge := picture.end.y
	var fade := Color(BASE[tier],0)
	draw_polygon(PackedVector2Array([Vector2(10,edge-60),picture.end-Vector2(0,60),picture.end,Vector2(10,edge)]),
		PackedColorArray([fade,fade,BASE[tier],BASE[tier]]))
	var valley := Rect2(9,382,size.x-18,129)
	var mountain := Ink.LAKE.get_size()
	draw_texture_rect_region(Ink.LAKE,valley,Rect2(mountain*Vector2(0,0.6),mountain*Vector2(1,0.4)),Color(1,1,1,0.40))
	draw_polygon(PackedVector2Array([valley.position,Vector2(valley.end.x,382),valley.end,Vector2(9,511)]),
		PackedColorArray([BASE[tier],BASE[tier],fade,fade]))
	Art.centered(self,brush,Rect2(15,213,size.x-30,57),accessibility_name,mini(33,315/maxi(1,accessibility_name.length())),Ink.PAPER)
	Ink.rule(self,Vector2(center,276),center-32,Color(tint,0.8))
	var baseline := RULE_BOUNDS.position+Vector2(0,font.get_ascent(rule_size))
	draw_multiline_string(font,baseline,rule_text,HORIZONTAL_ALIGNMENT_LEFT,RULE_BOUNDS.size.x,rule_size,-1,Art.IVORY,Art.WRAP)
	Ink.rule(self,Vector2(center,470),77,Color(tint,0.73),34)
	Art.centered(self,brush,Rect2(0,451,size.x,38),RANK[tier],22,tint)
	if numbered and card_id in Cards.official_ids:
		Art.centered(self,font,Rect2(20,451,72,38),"#%d"%card_id,18,tint)
	if highlight > 0.0:
		for i in range(12):
			var u := fposmod(i*0.75488+highlight*0.26,1.0)
			var pos := Vector2(26+i*27,224-135*u)
			Ink.diamond(self,pos,2.2,Color(tint,sin(PI*u)*highlight))
	if sweep > 0.0:
		var x := lerpf(48,size.x-48,sweep)
		var opacity := sin(PI*sweep)
		for y in [5,size.y-5]:
			draw_line(Vector2(x-16,y),Vector2(x+16,y),Color(tint,opacity),3,true)
			draw_circle(Vector2(x,y),4,Color(Color.WHITE,opacity),true,-1,true)
		var streak := PackedVector2Array([Vector2(x+5,10),Vector2(x+38,10),Vector2(x-5,210),Vector2(x-38,210)])
		draw_colored_polygon(streak,Color(1,0.94,0.64,0.24*opacity))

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
	motion.tween_property(self, "scale", resting_scale * (1.024 if active else 1.0), 0.14)
	motion.tween_property(self, "highlight", 1.0 if active else 0.0, 0.14)

# Fold down to a lit edge, swap the illustration and text together, then
# open with a slight overshoot and a gold sweep across the new face.
func reroll_to(id: int) -> Tween:
	disabled = true
	_animate()
	Ink.cue(self,Ink.CHOICE_CUE)
	motion.tween_property(self,"scale",resting_scale*Vector2(0.018,1.045),0.17).set_ease(Tween.EASE_IN)
	motion.tween_property(self,"highlight",1.0,0.14)
	motion.tween_callback(_swap_face.bind(id)).set_delay(0.17)
	motion.tween_property(self,"scale",resting_scale*Vector2(1.03,1.01),0.22).from(resting_scale*Vector2(0.018,1.045)).set_delay(0.17).set_ease(Tween.EASE_OUT)
	motion.tween_property(self,"scale",resting_scale,0.13).from(resting_scale*Vector2(1.03,1.01)).set_delay(0.39)
	motion.tween_property(self,"sweep",1.0,0.36).from(0.0).set_delay(0.18)
	motion.tween_property(self,"highlight",0.0,0.22).from(1.0).set_delay(0.32)
	return motion

func _swap_face(id: int) -> void:
	card_id = id
	present(Cards.CARDS[id],Illustrations.icon(id))

func confirm_choice(selected: bool) -> void:
	disabled = true
	_animate()
	if selected:
		Ink.cue(self,Ink.CHOICE_CUE)
		motion.tween_property(self, "highlight", 1.0, 0.08)
		motion.tween_property(self, "scale", resting_scale * 0.985, 0.08)
		motion.tween_property(self, "scale", resting_scale * 1.035, 0.20).set_delay(0.08)
		motion.tween_property(self, "sweep", 1.0, 0.38)
	else:
		motion.tween_property(self, "modulate", Color(0.67, 0.72, 0.69, 0.6), 0.22)
		motion.tween_property(self, "scale", resting_scale, 0.15)
