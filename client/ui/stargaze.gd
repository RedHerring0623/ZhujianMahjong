extends "res://ui/menu_style.gd"

signal confirmed(order: Array)
const HandTile = preload("res://ui/hand_tile.gd")
const Tiles = preload("res://game/tiles.gd")

var tiles: Array
var wildcard := -1
var order: Array
var slots: Array[HandTile] = []

func _ready() -> void:
	super()
	size = Vector2(maxi(300,72 * tiles.size() + 64), 250)
	position = Vector2(720, 375) - size / 2
	order = range(tiles.size())
	place(label(self,"观星",30,Ink.PAPER),33,14,88,37)
	if tiles.size()>1:
		place(label(self,"拖动交换顺序",16,Art.DIM),size.x-138,14,125,39)
	var start := 0.5*(size.x-72*tiles.size()+8)
	for i in range(order.size()):
		var slot := HandTile.new()
		slots.append(slot)
		add_child(slot)
		place(slot,start+72*i,60,64,103)
		slot.mouse_default_cursor_shape = Control.CURSOR_DRAG
		slot.set_drag_forwarding(_drag.bind(i), _can_drop.bind(i), _drop.bind(i))
		_show_tile(i)
	var confirm := button(self, "确认顺序并摸牌", func(): confirmed.emit(order.duplicate()))
	Ink.primary_button(confirm)
	place(confirm,(size.x-202)/2,182,202,45)

func _show_tile(i: int) -> void:
	var slot := slots[i]
	slot.tile = tiles[order[i]]
	slot.is_wildcard = slot.tile == wildcard
	slot.accessibility_name = Tiles.title(slot.tile)
	slot.queue_redraw()

func _drag(at: Vector2, i: int) -> Variant:
	var slot := slots[i]
	var preview := HandTile.new()
	preview.tile = slot.tile
	preview.is_wildcard = slot.is_wildcard
	preview.size = slot.size
	var drag_image := Control.new()
	drag_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_image.add_child(preview)
	preview.position = -at
	slot.set_drag_preview(drag_image)
	slot.modulate.a = 0.4
	return slot

func _can_drop(_at: Vector2, data: Variant, i: int) -> bool:
	return data is HandTile and data != slots[i] and slots.has(data)

func _drop(at: Vector2, data: Variant, i: int) -> void:
	if not _can_drop(at, data, i):
		return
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
		Ink.diamond(self,p,4.5 if i==0 else 2.6,Ink.GOLD if i==0 else Ink.LINE)
		if i>0:
			draw_line(p-Vector2(64,0),p-Vector2(8,0),Ink.LINE,1,true)
