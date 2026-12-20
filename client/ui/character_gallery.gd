extends "res://ui/menu_style.gd"

signal chosen(id: int)
signal preview(id: int)
signal closed
const Characters = preload("res://game/characters.gd")
const Voice = preload("res://ui/character_voice.gd")
const Portrait = preload("res://ui/character_art.gd")
const CARD := Vector2(300,460)
var selected := Characters.FIRST_PICK
var locked := 0
var pending := false
var ready_count := 0
var current := 0 # A saved local preference opens the gallery from the menu.
var confirm: Button
var cards := {}
var available := Characters.ROSTER.keys()

func _ready() -> void:
	super()
	name = "CharacterGallery"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	if current:
		selected = current
		place(button(self,"返回主菜单",_close),1154,24,209,73)
	var index := 0
	var stride := minf(328.0,1350.0/available.size())
	var factor := minf(1.0,(stride-18.0)/CARD.x)
	for id in available:
		var b := BaseButton.new()
		b.name = "Character%d"%id
		b.accessibility_name = Characters.ROSTER[id].name
		b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		b.size = CARD
		b.scale = Vector2.ONE*factor
		b.position.x = roundf(720+stride*(index-(available.size()-1)*0.5)-CARD.x*factor/2)
		b.draw.connect(_paint_portrait.bind(b,id))
		b.pressed.connect(_select.bind(id))
		b.mouse_entered.connect(b.queue_redraw)
		b.mouse_exited.connect(b.queue_redraw)
		b.focus_entered.connect(b.queue_redraw)
		b.focus_exited.connect(b.queue_redraw)
		if Voice.BANKS.has(id):
			b.accessibility_name += "，点击试听"
			b.tooltip_text = "点击立绘试听角色语音"
			b.draw.connect(_draw_preview_tag.bind(b))
		add_child(b)
		cards[id] = b
		index+=1
	confirm = button(self,"",_confirm)
	confirm.name = "ConfirmCharacter"
	confirm.add_theme_font_size_override("font_size",31)
	Ink.primary_button(confirm)
	confirm.add_theme_color_override("font_disabled_color",Ink.PAPER)
	place(confirm,1014,739,316,80)
	_update()

func _draw_preview_tag(b: BaseButton) -> void:
	if b.disabled:
		return
	var tag := Rect2(12,b.size.y-113,110,40)
	Art.box(b,tag,Color("#082629ed"),4,Color(Ink.GOLD,0.8))
	var p := tag.position+Vector2(23,20)
	b.draw_colored_polygon(PackedVector2Array([p+Vector2(-9,-5),p+Vector2(-4,-5),p+Vector2(3,-11),
		p+Vector2(3,11),p+Vector2(-4,5),p+Vector2(-9,5)]),Ink.GOLD)
	for radius in [9,15]:
		b.draw_arc(p,radius,-0.7,0.7,12,Ink.GOLD,2.0,true)
	Art.centered(b,font,Rect2(tag.position+Vector2(43,0),Vector2(61,40)),"试听",23,Ink.PAPER)

func _select(id: int) -> void:
	if locked or pending: return
	if selected!=id: Ink.cue(self,Ink.CHOICE_CUE)
	selected = id
	_update()
	preview.emit(id)

func _confirm() -> void:
	if locked or pending or selected==current: return
	if current:
		chosen.emit(selected)
		return
	pending = true
	_update()
	chosen.emit(selected)

func layout_phone() -> void:
	queue_redraw()

func _close() -> void:
	hide()
	closed.emit()
	queue_free()

func _unhandled_key_input(event: InputEvent) -> void:
	if current and not Phone.active and event.pressed and not event.echo and event.keycode==KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if not Phone.close_dialog(get_parent()):
			_close()

func sync(view: Dictionary, retry := false) -> void:
	locked = int(view.character)
	ready_count = int(view.ready)
	if locked: selected = locked
	if locked or retry: pending = false
	_update()

func _update() -> void:
	if not is_node_ready() and confirm==null: return
	for id in cards:
		var b: BaseButton = cards[id]
		b.disabled = pending or locked!=0
		b.position.y = roundf(370-CARD.y*b.scale.y/2)-(16 if id==selected else 0)
		b.queue_redraw()
	confirm.disabled = pending or locked!=0 or selected==current
	if current:
		confirm.text = "当前使用中" if selected==current else "切换为"+Characters.ROSTER[selected].name
	else:
		confirm.text = ("已确认 · 等待其他人" if locked else "正在确认…") if confirm.disabled else "选定"+Characters.ROSTER[selected].name
	queue_redraw()

func _paint_portrait(b: BaseButton, id: int) -> void:
	var hero: Dictionary = Characters.ROSTER[id]
	var ink := Color(hero.color)
	var box := Rect2(Vector2.ZERO,CARD)
	var chosen_now := id==selected
	var hot := (b.is_hovered() or b.has_focus()) and not b.disabled
	b.draw_rect(box.grow(5),Color("#031416ad"))
	b.draw_rect(box,ink.darkened(0.57))
	if chosen_now:
		Portrait.active_card(b,id)
	else:
		b.draw_texture_rect(Portrait.portrait(id),Rect2(0,0,300,400),false,Color.WHITE if hot else Color("#f0ede2"))
	var rim := Ink.GOLD if chosen_now else (Ink.PAPER if hot else Ink.LINE)
	b.draw_rect(box.grow(2),rim,false,4 if chosen_now else 1.5,true)
	if chosen_now:
		b.draw_rect(box.grow(-5),Color(Ink.GOLD,0.9),false,1.2,true)
		Ink.diamond(b,Vector2(150,462),9,Ink.GOLD)
		Ink.diamond(b,Vector2(150,462),4,Ink.INK)
	var job: String = hero.trade
	var banner := Rect2(16 if chosen_now else 245,0,39,job.length()*29+27)
	b.draw_rect(banner,ink)
	b.draw_rect(banner.grow(-4),Color(Ink.PAPER,0.52),false,1)
	for j in job.length():
		Art.centered(b,heading,Rect2(banner.position.x,12+j*29,39,30),job[j],24,Ink.PAPER)
	b.draw_line(Vector2(0,400),Vector2(300,400),rim,2)
	Art.centered(b,heading,Rect2(9,401,152,56),hero.name,37,Ink.PAPER)
	Ink.diamond(b,Vector2(163,430),4,Ink.GOLD)
	Art.centered(b,font,Rect2(172,401,118,56),Characters.RULES[id].name,26,Ink.GOLD)

func _draw() -> void:
	var screen := Phone.screen if Phone.active else Rect2(Vector2.ZERO,Phone.BASE)
	draw_texture_rect(Ink.LAKE,screen,false)
	draw_rect(screen,Color("#01171d70"))
	Ink.rule(self,Vector2(720,49),340,Ink.LINE,131)
	Art.centered(self,heading,Rect2(495,14,450,65),"切换角色" if current else "选择角色",48,Ink.PAPER)
	var subtitle := "五局固定　·　每局一次主动技能　·　已选 %d / 4"%ready_count
	if current:
		Art.label(self,font,Vector2(78,69),"当前角色　"+Characters.ROSTER[current].name,27 if Phone.active else 23,Ink.GOLD)
		subtitle = "在本地房间启用角色后生效，续局保留原角色"
	Art.centered(self,font,Rect2(220,74,1000,36),subtitle,24 if Phone.active else 21,Art.IVORY)
	var hero: Dictionary = Characters.ROSTER[selected]
	var rules: Dictionary = Characters.RULES[selected]
	Ink.panel(self,Rect2(77,627,1286,218),Color("#09272af7"),Ink.LINE)
	var pt := 26 if Phone.active else 23
	Portrait.line(self,heading,Rect2(106,641,875,45),"“"+hero.quote+"”",29,Ink.PAPER)
	for j in 2:
		var y := 692+44*j
		var badge := Rect2(107,y,139,36)
		var tint := Ink.GOLD if not j else Ink.JADE
		Art.box(self,badge,Color(tint,0.08),3,Color(tint,0.45))
		Portrait.line(self,font,badge,("主动 · "+rules.name) if not j else ("被动 · "+hero.passive),22,tint,true)
		Portrait.line(self,font,Rect2(264,y,706,36),hero.active if not j else hero.effect,pt,Art.IVORY)
	Portrait.line(self,font,Rect2(107,782,874,42),"示例　"+hero.example,pt-1,Art.DIM)
	draw_line(Vector2(990,651),Vector2(990,821),Color(Ink.LINE,0.65))
	var tiles: Array = hero.sample
	for i in tiles.size():
		var x := 1144+(i-(tiles.size()-1)*0.5)*62+(18 if i>=2 else -18)
		Art.face(self,Rect2(x,647,56,76),tiles[i])
	Art.centered(self,font,Rect2(1154 if tiles.size()==4 else 1185,649,36,72),"→",26,Ink.GOLD)
