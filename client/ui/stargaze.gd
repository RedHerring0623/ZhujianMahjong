extends "res://ui/menu_style.gd"

signal confirmed(order: Array)
const HandTile = preload("res://ui/hand_tile.gd")
const Cards = preload("res://game/augments.gd")
const Tiles = preload("res://game/tiles.gd")

var tiles: Array
var caption := "观星"
var choose_one := false
var wildcard := -1
var order: Array
var slots: Array[HandTile] = []
var selected := -1

static func hint(id: int) -> String:
	var name_text: String = Cards.CARDS.get(id,{}).get("title","观星")
	var effect := Cards.trait_for(id,"reorder")
	return name_text+(" · 选一张摸入" if effect.get("take_first",false) and effect.count==2 else " · 排列牌墙顶")

func _ready() -> void:
	super()
	size = Vector2(maxi(300,72 * tiles.size() + 64), 250)
	position = Vector2(720, 375) - size / 2
	if Phone.active:
		pivot_offset = size/2
		scale = Vector2.ONE*1.38
	order = range(tiles.size())
	choose_one = choose_one and tiles.size()==2
	if choose_one: selected = 0
	var width := size.x-200 if tiles.size()>1 else size.x-55
	place(label(self,caption,mini(30,int(width)/maxi(1,caption.length())),Ink.PAPER),28,14,width,37)
	if choose_one:
		place(label(self,"点选要摸的牌",19 if Phone.active else 17,Art.DIM),size.x-145,14,132,39)
	elif tiles.size()>1:
		if Phone.active:
			place(label(self,"点两张交换顺序",19,Art.DIM),size.x-158,14,146,39)
		else:
			place(label(self,"拖动交换顺序",16,Art.DIM),size.x-138,14,125,39)
	var start := 0.5*(size.x-72*tiles.size()+8)
	for i in range(order.size()):
		var slot := HandTile.new()
		slots.append(slot)
		add_child(slot)
		place(slot,start+72*i,60,64,103)
		if choose_one:
			slot.pressed.connect(_choose.bind(i))
		else:
			slot.mouse_default_cursor_shape = Control.CURSOR_DRAG
			slot.set_drag_forwarding(_drag.bind(i), _can_drop.bind(i), _drop.bind(i))
			if Phone.active and tiles.size()>1:
				slot.pressed.connect(_pick.bind(i))
		_show_tile(i)
	var confirm := button(self, "确认摸入" if choose_one else "确认顺序并摸牌", func(): confirmed.emit(order.duplicate()))
	Ink.primary_button(confirm)
	if Phone.active:
		confirm.add_theme_font_size_override("font_size",21)
		confirm.custom_minimum_size.y = 54
	place(confirm,(size.x-202)/2,182,202,45)

func _choose(index: int) -> void:
	selected = index
	order = [index,1-index]
	queue_redraw()

func _pick(index: int) -> void:
	if selected < 0:
		selected = index
		slots[index].armed = true
	elif selected == index:
		_clear_selection()
	else:
		_drop(Vector2.ZERO,slots[selected],index)

func _clear_selection() -> void:
	if selected >= 0:
		slots[selected].armed = false
		selected = -1

func _show_tile(i: int) -> void:
	var slot := slots[i]
	slot.tile = tiles[order[i]]
	slot.is_wildcard = slot.tile == wildcard
	slot.accessibility_name = Tiles.title(slot.tile)
	slot.queue_redraw()

func _drag(at: Vector2, i: int) -> Variant:
	_clear_selection()
	var slot := slots[i]
	var preview := HandTile.new()
	preview.tile = slot.tile
	preview.is_wildcard = slot.is_wildcard
	preview.size = slot.size
	var drag_image := Control.new()
	drag_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_image.add_child(preview)
	preview.position = Vector2(-32,-127) if Phone.active else -at
	slot.set_drag_preview(drag_image)
	slot.modulate.a = 0.4
	return slot

func _can_drop(_at: Vector2, data: Variant, i: int) -> bool:
	return data is HandTile and data != slots[i] and slots.has(data)

func _drop(at: Vector2, data: Variant, i: int) -> void:
	if not _can_drop(at, data, i):
		return
	_clear_selection()
	var source := slots.find(data)
	var previous: int = order[source]
	order[source] = order[i]
	order[i] = previous
	_show_tile(source)
	_show_tile(i)

func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		for slot in slots:
			slot.modulate.a = 1.0

func _draw() -> void:
	Ink.panel(self,Rect2(Vector2.ZERO,size),Ink.INK,Ink.GOLD)
	Ink.stroke(self,Rect2(17,8,152,51))
	Ink.rule(self,Vector2(size.x/2,54),size.x/2-28,Ink.LINE)
	for i in range(slots.size()):
		var p := Vector2(slots[i].position.x+32,167)
		if choose_one and i==selected:
			draw_rect(Rect2(slots[i].position+Vector2(-1,1),slots[i].size-Vector2(-2,2)),Ink.GOLD,false,3.0,true)
		var chosen := (i==selected if choose_one else i==0)
		Ink.diamond(self,p,4.5 if chosen else 2.6,Ink.GOLD if chosen else Ink.LINE)
		if i>0:
			draw_line(p-Vector2(64,0),p-Vector2(8,0),Ink.LINE,1,true)
