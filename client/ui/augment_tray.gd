extends RefCounted

signal changed

const Round = preload("res://game/round.gd")
const Augments = preload("res://game/augments.gd")
const Ink = preload("res://ui/ink.gd")
const Art = preload("res://ui/art.gd")
const Layout = preload("res://ui/table_layout.gd")
const Phone = preload("res://ui/phone.gd")
const HandTile = preload("res://ui/hand_tile.gd")
const Tiles = preload("res://game/tiles.gd")

enum Area { HAND, POOL, SELECTION, BENCH }

var game: Round
var staged: Array[int] = []
var pool_slot := -1

func inline_active() -> bool:
	return game.phase == Round.Phase.EXCHANGE or selecting_tiles()

func selecting_tiles() -> bool:
	return game.phase in [Round.Phase.REFORGE, Round.Phase.CARRY]

func selection_limit() -> int:
	return 5 if game.phase == Round.Phase.CARRY else game.reforge_limit()

func hand_pool() -> Array:
	return game.carry_pool if game.phase == Round.Phase.CARRY else game.hands[0]

func hand_drop_zone(parent: Control) -> void:
	# The gaps and empty ends of the hand also receive returned or newly drawn tiles.
	var strip := Control.new()
	strip.position = Layout.hand_area().position
	strip.size = Layout.hand_area().size
	bind_tile(strip, Area.HAND, -1)
	parent.add_child(strip)

func populate(parent: Control, font: Font) -> void:
	var selection := selecting_tiles()
	var faces: Array = staged if selection else game.exchange_pool
	var count := selection_limit() if selection else faces.size()
	var area := Area.SELECTION if selection else Area.POOL
	var ink: Color = Augments.CARDS[game.augment].color
	var rect := Layout.augment_tray(count)
	var tray := Control.new()
	tray.position = rect.position
	tray.size = rect.size
	var caption := "%s · 换牌区 %d 张" % [Augments.CARDS[game.augment].title, count]
	if selection:
		var title := "下盘起手" if game.phase == Round.Phase.CARRY else "变形区"
		caption = "%s · %d / %d" % [title, staged.size(), count]
	tray.draw.connect(func():
		Ink.panel(tray,Rect2(Vector2.ZERO,rect.size),Ink.INK,ink)
		Ink.rule(tray,Vector2(rect.size.x/2,48),rect.size.x/2-29,Color(ink,0.5))
		Art.centered(tray,font,Rect2(0,0,rect.size.x,48),caption,26 if Phone.active else 22,ink))
	bind_tile(tray,area,-1)
	parent.add_child(tray)
	for i in range(count):
		var face: int = faces[i] if i < faces.size() else -1
		var slot := Button.new() if Phone.active else Control.new()
		var bounds := Layout.augment_slot(i,count)
		slot.position = bounds.position - rect.position
		slot.size = bounds.size
		slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if face >= 0 else Control.CURSOR_ARROW
		if slot is Button:
			slot.flat = true
			slot.focus_mode = Control.FOCUS_NONE
			slot.accessibility_name = Tiles.title(face) if face >= 0 else "空位"
			if face >= 0:
				slot.pressed.connect(_tap_pool.bind(area,face,i))
			if i == pool_slot:
				slot.position.y -= 9
		else:
			slot.tooltip_text = Tiles.title(face) if face >= 0 else "拖入手牌"
		slot.draw.connect(func():
			var tile_rect := Rect2(Vector2.ZERO,slot.size)
			if face < 0:
				Art.box(slot,tile_rect,Ink.SHADE,4,Ink.LINE)
				Ink.diamond(slot,tile_rect.get_center(),4.5,Color(ink,0.46))
			else:
				Art.face(slot,tile_rect,face)
				if i == pool_slot:
					slot.draw_rect(tile_rect.grow(2),Art.GOLD,false,4)
				if face == game.wildcard:
					Art.wildcard_corner(slot,font,tile_rect))
		bind_tile(slot,area,face,i)
		tray.add_child(slot)

func _tap_pool(area: Area, face: int, index: int) -> void:
	if area == Area.SELECTION or game.needs_exchange_draw():
		_drop(Vector2.ZERO,{"area":area,"face":face,"index":index},Area.HAND,-1,-1)
	else:
		pool_slot = -1 if pool_slot == index else index
		changed.emit()

func tap_hand(face: int) -> void:
	if selecting_tiles():
		_drop(Vector2.ZERO,{"area":Area.HAND,"face":face,"index":-1},Area.SELECTION,-1,-1)
	elif pool_slot >= 0:
		_drop(Vector2.ZERO,{"area":Area.POOL,"face":game.exchange_pool[pool_slot],"index":pool_slot},Area.HAND,face,-1)

func bind_tile(control: Control, area: Area, face: int, index := -1) -> void:
	var source := Callable()
	if face >= 0:
		source = _start_drag.bind(control,area,face,index)
	control.set_drag_forwarding(source,_can_drop.bind(area,face,index),_drop.bind(area,face,index))

func _start_drag(_pos: Vector2, control: Control, area: Area, face: int, index: int) -> Variant:
	HandTile.drag_preview(control,face,game.wildcard)
	return {"area":area,"face":face,"index":index}

func _can_drop(_pos: Vector2, data: Variant, dest: Area, face: int, index: int) -> bool:
	if not (data is Dictionary and data.has_all(["area","face","index"])):
		return false
	if data.area == Area.BENCH:
		return dest == Area.HAND and data.index >= 0 and data.index < game.bench.size() and game.bench[data.index] == data.face
	match game.phase:
		Round.Phase.EXCHANGE:
			if data.area == Area.POOL and dest == Area.HAND:
				return game.needs_exchange_draw() or face >= 0
			return not game.needs_exchange_draw() and data.area == Area.HAND and dest == Area.POOL and index >= 0
		Round.Phase.REFORGE, Round.Phase.CARRY:
			if data.area == Area.HAND and dest == Area.SELECTION:
				return staged.size() < selection_limit() and hand_pool().count(data.face) > staged.count(data.face)
			return data.area == Area.SELECTION and dest == Area.HAND
		Round.Phase.DISCARD, Round.Phase.CLAIM:
			return data.area == Area.HAND and dest == Area.BENCH and game.has_ability(0,"bench") and not game.listening(0)
	return false

func _drop(pos: Vector2, data: Variant, dest: Area, face: int, index: int) -> void:
	if not _can_drop(pos,data,dest,face,index):
		return
	if data.area == Area.BENCH:
		if game.set_bench(data.index,-1):
			changed.emit()
		return
	match game.phase:
		Round.Phase.EXCHANGE:
			var pool_index: int = data.index if dest == Area.HAND else index
			var outgoing: int = face if dest == Area.HAND else data.face
			var hand_index: int = game.hands[0].find(outgoing) if not game.needs_exchange_draw() else -1
			if not game.exchange_pick(pool_index,hand_index):
				return
			pool_slot = -1
		Round.Phase.REFORGE, Round.Phase.CARRY:
			if dest == Area.SELECTION:
				staged.append(data.face)
			else:
				staged.remove_at(data.index)
		_:
			if not game.set_bench(index,data.face):
				return
	changed.emit()
