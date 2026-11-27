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
	size = Vector2(72 * tiles.size() + 64, 226)
	position = Vector2(720, 375) - size / 2
	order = range(tiles.size())
	place(label(self, "观星", 24, Art.GOLD), 32, 8, 100, 40)
	for i in range(order.size()):
		var slot := HandTile.new()
		slots.append(slot)
		add_child(slot)
		place(slot, 32 + 72*i, 48, 64, 103)
		slot.mouse_default_cursor_shape = Control.CURSOR_DRAG
		slot.set_drag_forwarding(_drag.bind(i), _can_drop.bind(i), _drop.bind(i))
		_show_tile(i)
	var confirm := button(self, "确认顺序并摸牌", func(): confirmed.emit(order.duplicate()))
	place(confirm, (size.x - 202) / 2, 165, 202, 45)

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
	Art.box(self, Rect2(Vector2.ZERO, size), Color("#14342c"), 12, Art.GOLD)
