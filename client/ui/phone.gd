extends Node

# The shared table and animation coordinates stay centred at (720,450).
# Extra horizontal space belongs to the controls. Artwork may extend under a cutout.
const Ink = preload("res://ui/ink.gd")
const BASE := Vector2(1440,900)
static var active := OS.has_feature("android") or (OS.has_feature("editor") and OS.get_cmdline_user_args().has("--phone"))
static var extra := 0.0
static var screen := Rect2(Vector2.ZERO,BASE)

var page: Control
var rearrange: Callable
var back: Callable
var check_in := 0.0

static func mount(root: Control, layout: Callable, go_back: Callable) -> void:
	if not active:
		return
	var device := new()
	device.page = root
	device.rearrange = layout
	device.back = go_back
	root.add_child(device)

static func fit(view: Rect2, safe: Rect2) -> Transform2D:
	safe = view.intersection(safe)
	if not safe.has_area():
		safe = view
	var zoom := minf(safe.size.x/BASE.x,safe.size.y/BASE.y)
	return Transform2D(0,Vector2.ONE*zoom,0,safe.get_center()-BASE*zoom/2)

static func bounds() -> Rect2:
	return Rect2(-extra,0,BASE.x+extra*2,BASE.y)

func _ready() -> void:
	get_tree().quit_on_go_back = false
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	page.set_anchors_preset(Control.PRESET_TOP_LEFT)
	page.size = BASE
	get_viewport().size_changed.connect(_layout)
	_layout(true)

func _process(delta: float) -> void:
	# Reversing landscape can move a camera cutout without resizing the window.
	check_in -= delta
	if check_in <= 0:
		check_in = 0.3
		_layout()

func _layout(first := false) -> void:
	var view := get_viewport().get_visible_rect()
	if not view.has_area():
		return
	var safe := view
	if OS.has_feature("android"):
		var pixels := Rect2(DisplayServer.get_display_safe_area())
		safe = view.intersection(get_viewport().get_screen_transform().affine_inverse()*pixels)
		if not safe.has_area():
			safe = view
	_place(view,safe,first)

func _place(view: Rect2, safe: Rect2, first := false) -> void:
	var placement := fit(view,safe)
	var area := placement.affine_inverse()*view
	# Paint enough backdrop for either landscape orientation. When only the
	# cutout changes sides, translate the page without rebuilding its controls.
	area = area.merge(Rect2(BASE-area.end,area.size))
	var margin := clampf((safe.size.x/placement.x.x-BASE.x)/2,0,380)
	if not page.position.is_equal_approx(placement.origin):
		page.position = placement.origin
	if not page.scale.is_equal_approx(placement.get_scale()):
		page.scale = placement.get_scale()
	if not first and area.is_equal_approx(screen) and is_equal_approx(margin,extra):
		return
	screen = area
	extra = margin
	page.queue_redraw()
	rearrange.call()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_inside_tree():
		_go_back()

func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_go_back()

func _go_back() -> void:
	if get_viewport().gui_get_focus_owner() is LineEdit:
		get_viewport().gui_release_focus()
		if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
			DisplayServer.virtual_keyboard_hide()
	elif not close_dialog(page):
		back.call()

static func close_dialog(root: Control) -> bool:
	var dialog := root.get_node_or_null("PhoneDialog")
	if dialog == null:
		return false
	root.remove_child(dialog)
	dialog.queue_free()
	return true

# Keep Android's Back button and the visible cancel action equivalent.
static func dialog(root: Control, title: String, message: String, actions: Array, cancel: String) -> void:
	close_dialog(root)
	var dim := ColorRect.new()
	dim.name = "PhoneDialog"
	dim.color = Color("#020f14d9")
	dim.position = screen.position
	dim.size = screen.size
	root.add_child(dim)
	var width := maxf(760,280*(actions.size()+1))
	var panel := Control.new()
	panel.size = Vector2(width,350)
	panel.position = BASE/2-panel.size/2-dim.position
	dim.add_child(panel)
	panel.draw.connect(func(): Ink.panel(panel,Rect2(Vector2.ZERO,panel.size),Ink.INK,Ink.GOLD))
	for i in range(2):
		var caption := Label.new()
		caption.text = title if i == 0 else message
		caption.add_theme_color_override("font_color",Ink.GOLD if i == 0 else Ink.PAPER)
		caption.add_theme_font_size_override("font_size",40 if i == 0 else 29)
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.position = Vector2(38,32 if i == 0 else 111)
		caption.size = Vector2(width-76,68 if i == 0 else 90)
		panel.add_child(caption)
	var choices := [[cancel,Callable()]] + actions
	var step := (width-68)/choices.size()
	for i in range(choices.size()):
		var b := Button.new()
		b.text = choices[i][0]
		b.add_theme_font_size_override("font_size",30)
		for state in ["normal","hover","pressed","focus"]:
			b.add_theme_stylebox_override(state,Ink.skin(state))
		if i == 0:
			Ink.primary_button(b)
		b.position = Vector2(44+i*step,223)
		b.size = Vector2(step-20,84)
		var action: Callable = choices[i][1]
		b.pressed.connect(func():
			close_dialog(root)
			if action.is_valid():
				action.call())
		panel.add_child(b)
