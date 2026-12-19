extends "res://ui/menu_style.gd"

const Scenery = preload("res://ui/teahouse/scenery.gd")
const Icons = preload("res://assets/teahouse/icons.svg")
const GLYPHS := ["search","refresh","plus","close","lock","copy","chat","person","friends","letter","gear","play","quick","back","exit","crown","bots","pin","flag","history","cup","expand","face","ready","add","rank","send","notice","hint","sort","tiles","ban"]
const PLATE := Color("#09272bf5")
const JADE := Color("#83decc")
const FAINT := Color("#b0c8be")
const CORAL := Color("#ffad8f")
const PAPER := Color("#fff1ce")
const GOLD := Color("#e7c887")
const LINE := Color("#9a895c70")
const BORDER := Color("#487069")
const MIDDLE := HORIZONTAL_ALIGNMENT_CENTER
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT
const LEFT := HORIZONTAL_ALIGNMENT_LEFT
var mobile := Phone.active
var hit := 74 if Phone.active else 48

static func icon(key: String) -> AtlasTexture:
	var index := GLYPHS.find(key)
	assert(index >= 0)
	var texture := AtlasTexture.new()
	texture.atlas = Icons
	texture.region = Rect2(index%8*64,floori(index/8.0)*64,64,64)
	texture.filter_clip = true
	return texture

static func wipe(contents: Node) -> void:
	for child in contents.get_children():
		contents.remove_child(child)
		child.queue_free()

static func position_at(parent: Control, item: Control, rect: Rect2) -> void:
	parent.add_child(item)
	item.position = rect.position
	item.size = rect.size

func txt(parent: Control, text: String, rect: Rect2, pt := 21, color := PAPER, align := LEFT, brush := false) -> Label:
	var line := Label.new()
	line.text = text
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.horizontal_alignment = align
	line.add_theme_font_override("font",heading if brush else font)
	line.add_theme_font_size_override("font_size",pt)
	line.add_theme_color_override("font_color",color)
	position_at(parent,line,rect)
	return line

func box(parent: Control, rect: Rect2, fill := PLATE, ornate := true) -> Control:
	var panel := Control.new()
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	position_at(parent,panel,rect)
	panel.draw.connect(func():
		var area := Rect2(Vector2.ZERO,panel.size)
		if ornate:
			Ink.panel(panel,area,fill)
		else:
			Art.box(panel,area,fill,6))
	return panel

func picture(parent: Control, texture: Texture2D, rect: Rect2, tint := Color.WHITE) -> TextureRect:
	var image := TextureRect.new()
	image.texture = texture
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = MOUSE_FILTER_IGNORE
	image.modulate = tint
	if texture is AtlasTexture and texture.atlas==Scenery.AVATARS:
		var rounded := ShaderMaterial.new()
		rounded.shader = preload("res://ui/teahouse/portrait.gdshader")
		rounded.set_shader_parameter("centre",texture.region.get_center()/Scenery.AVATARS.get_size())
		rounded.set_shader_parameter("span",texture.region.size/Scenery.AVATARS.get_size())
		image.material = rounded
	position_at(parent,image,rect)
	return image

func glyph(parent: Control, key: String, rect: Rect2, tint := GOLD) -> TextureRect:
	return picture(parent,icon(key),rect,tint)

func btn(parent: Control, caption: String, rect: Rect2, action: Callable, kind := "normal", symbol := "", pt := 0) -> Button:
	var b := Button.new()
	b.text = caption
	b.clip_text = true
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size",pt if pt else (26 if mobile else 20))
	b.add_theme_constant_override("h_separation",4)
	if symbol:
		b.icon = icon(symbol)
		b.add_theme_constant_override("icon_max_width",34 if mobile else 27)
		if not caption:
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		else:
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			var text_w := font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,b.get_theme_font_size("font_size")).x
			b.set_meta("inset",maxf(5,(rect.size.x-text_w-(38 if mobile else 31))*0.5))
	b.pressed.connect(action)
	button_style(b,kind)
	position_at(parent,b,rect)
	return b

func button_style(b: Button, kind: String) -> void:
	var primary := kind=="gold"
	var quiet := kind=="flat"
	var color := Ink.INK if primary else (CORAL if kind=="danger" else (GOLD if kind=="selected" else PAPER))
	for state in ["normal","hover","pressed","focus","disabled","hover_pressed"]:
		var style := Ink.skin(state,primary)
		style.content_margin_left = b.get_meta("inset",5)
		style.content_margin_right = 5
		style.set_corner_radius_all(5)
		if state=="normal" and not primary:
			style.bg_color = Color("#0f363a") if not quiet else Color.TRANSPARENT
			style.border_color = BORDER if not quiet else Color.TRANSPARENT
			if kind=="selected":
				style.bg_color = Color("#244940")
				style.border_color = GOLD
			if kind=="danger":
				style.bg_color = Color("#421f20")
				style.border_color = Color("#a05a46")
		if state=="disabled":
			style.bg_color = Color("#102e30")
		b.add_theme_stylebox_override(state,style)
	for state in ["","hover_","pressed_","hover_pressed_","focus_","disabled_"]:
		var disabled: bool = state=="disabled_"
		b.add_theme_color_override("font_"+state+"color",Color("#7d9992") if disabled else color)
		b.add_theme_color_override("icon_"+(state if state else "normal_")+"color",Color("#73908d") if disabled else (GOLD if color==PAPER else color))

func field(parent: Control, placeholder: String, rect: Rect2, limit: int, hidden := false) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = placeholder
	edit.accessibility_name = placeholder
	edit.max_length = limit
	edit.secret = hidden
	edit.clear_button_enabled = true
	if hidden:
		edit.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD
	edit.add_theme_font_size_override("font_size",25 if mobile else 20)
	edit.add_theme_color_override("font_placeholder_color",Color("#91afa8"))
	position_at(parent,edit,rect)
	return edit

func column(parent: Control, rect: Rect2, gap := 5) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 10
	position_at(parent,scroll,rect)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation",gap)
	scroll.add_child(rows)
	return rows

func row(parent: VBoxContainer, height: float, fill := Color("#15393be0")) -> Control:
	var item := Control.new()
	item.custom_minimum_size.y = height
	item.mouse_filter = MOUSE_FILTER_PASS
	item.draw.connect(func(): Art.box(item,Rect2(Vector2.ZERO,item.size),fill,5))
	parent.add_child(item)
	return item

func animate_open(panel: Control) -> void:
	panel.modulate.a = 0.15
	var target := panel.position
	panel.position.y += 12
	var t := panel.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(panel,"modulate:a",1.0,0.16)
	t.tween_property(panel,"position",target,0.16)
