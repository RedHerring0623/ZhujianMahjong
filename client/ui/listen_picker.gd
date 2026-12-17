extends Control

const Tiles = preload("res://game/tiles.gd")
const Scoring = preload("res://game/scoring.gd")
const Layout = preload("res://ui/table_layout.gd")
const Phone = preload("res://ui/phone.gd")
const HandTile = preload("res://ui/hand_tile.gd")
const Ink = preload("res://ui/ink.gd")
const Art = preload("res://ui/art.gd")

var board: Dictionary
var choices: Array = []
var declare: Callable
var font: Font
var hidden_controls: Array[CanvasItem] = []
var buttons: Array[HandTile] = []
var remaining: Array[int]
var patterns_by_choice := {}
var first := -1
var hovered := -1
var preview := {}

func start(view: Dictionary, discards: Array, right: Array, table_font: Font, submit: Callable) -> void:
	board = view
	font = table_font
	declare = submit
	for discard in discards:
		choices.append(Array(PackedInt32Array(discard)))
	remaining = _remaining()
	for child in get_parent().get_children():
		if child != self and child is CanvasItem and child.visible:
			hidden_controls.append(child)
			child.hide()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var order := Layout.hand_order(view.hand,view.wildcard,right)
	var locks := Array(PackedInt32Array(view.locks))
	for i in range(order.size()):
		var b := HandTile.new()
		b.tile = view.hand[order[i]]
		b.is_wildcard = b.tile == view.wildcard
		b.locked = locks.has(b.tile)
		locks.erase(b.tile)
		var slot := Layout.hand_slot(i,order.size(),right.size())
		b.position = slot.position - Vector2(0,7)
		b.size = slot.size + Vector2(0,15)
		b.add_theme_font_override("font",font)
		b.pressed.connect(_pick.bind(i))
		if not Phone.active:
			b.focus_entered.connect(_preview.bind(i))
		buttons.append(b)
		add_child(b)
	var cancel := Button.new()
	cancel.text = "取消听牌"
	cancel.position = Vector2(1185+Phone.extra,638) if Phone.active else Vector2(1190,680)
	cancel.size = Vector2(205,77) if Phone.active else Vector2(160,50)
	cancel.add_theme_font_override("font",font)
	cancel.add_theme_font_size_override("font_size",27 if Phone.active else 19)
	cancel.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	Ink.primary_button(cancel)
	cancel.pressed.connect(_close)
	add_child(cancel)
	_mark_discards()

func _remaining() -> Array[int]:
	var seen := Tiles.counts(board.hand)
	for who in range(4):
		for tile in board.rivers[who]:
			seen[int(tile)] += 1
		if who != int(board.seat):
			for tile in board.revealed[who]:
				seen[int(tile)] += 1
		for meld in board.melds[who]:
			for tile in meld.tiles:
				seen[int(tile)] += 1
	for tile in range(34):
		seen[tile] = maxi(0,4-seen[tile])
	return seen

func _matches(faces: Array, face: int) -> bool:
	if first < 0:
		return faces.has(face)
	var pair := [buttons[first].tile,face]
	pair.sort()
	return faces == pair

func _mark_discards() -> void:
	for i in range(buttons.size()):
		var b := buttons[i]
		b.listen_selected = i == first
		b.listen_candidate = not b.listen_selected and (not b.locked or board.meld_discard) and choices.any(func(faces): return _matches(faces,b.tile))
		b.disabled = not (b.listen_candidate or b.listen_selected)
		b.playable = not b.disabled
		b.armed = false
		b.modulate = Color("#858e86") if b.disabled else Color.WHITE
		b.mouse_default_cursor_shape = Control.CURSOR_ARROW if b.disabled else Control.CURSOR_POINTING_HAND
		b.queue_redraw()
	hovered = -1
	preview.clear()
	queue_redraw()

func _pick(index: int) -> void:
	if index == first:
		first = -1
		_mark_discards()
		_preview(index)
		return
	if not buttons[index].listen_candidate:
		return
	if not buttons[index].confirm_tap():
		_preview(index)
		return
	if choices[0].size() == 2 and first < 0:
		first = index
		_mark_discards()
		return
	var tiles := [buttons[index].tile]
	if first >= 0:
		tiles.append(buttons[first].tile)
		tiles.sort()
	_close()
	declare.call(tiles)

func _close() -> void:
	for child in hidden_controls:
		child.show()
	get_parent().remove_child(self)
	queue_free()

func face_at(point: Vector2) -> int:
	for i in range(buttons.size()):
		if buttons[i].get_rect().has_point(point):
			_preview(i)
			return buttons[i].tile
	_preview(-1)
	return -1

func _preview(index: int) -> void:
	if hovered == index:
		return
	hovered = index
	preview.clear()
	if index >= 0 and buttons[index].listen_candidate:
		for i in range(choices.size()):
			var faces: Array = choices[i]
			if not _matches(faces,buttons[index].tile):
				continue
			if not patterns_by_choice.has(i):
				var hand := Array(PackedInt32Array(board.hand))
				for tile in faces:
					hand.erase(tile)
				patterns_by_choice[i] = Scoring.wait_patterns(hand,board.melds[int(board.seat)],int(board.get("scoring_joker",board.wildcard)),
					posmod(int(board.seat)-int(board.dealer),4),maxi(0,int(board.number)-1)/4%4)
			preview.merge(patterns_by_choice[i])
	queue_redraw()

func _draw() -> void:
	if choices.is_empty(): return
	var hint := "点击高亮手牌，打出并听牌"
	if choices[0].size() == 2:
		hint = "英姿 · 选择第一张弃牌" if first < 0 else "已选%s · 点击第二张打出并听牌" % Tiles.title(buttons[first].tile)
	if Phone.active:
		hint = "点选亮牌查看听张，再点同一张打出并听牌"
		if choices[0].size() == 2:
			hint = "英姿 · 点选查看听张，再点同一张确认第一张" if first < 0 else "已选%s · 点选第二张，再点一次打出并听牌" % Tiles.title(buttons[first].tile)
		Ink.panel(self,Rect2(23-Phone.extra,628,1394+2*Phone.extra,97))
		Art.label(self,font,Vector2(63-Phone.extra,687),hint,28,Art.IVORY)
	else:
		Ink.panel(self,Rect2(40,663,1350,81))
		Ink.diamond(self,Vector2(60,705),4.5,Ink.GOLD)
		Art.label(self,font,Vector2(72,714),hint,24,Art.IVORY)
	if preview.is_empty(): return
	var faces := preview.keys()
	faces.sort()
	var total := 0
	for face in faces:
		total += remaining[face]
	var title := "打%s后可胡" % Tiles.title(buttons[hovered].tile)
	if choices[0].size() == 2:
		title = "选作第一张时的可能听张" if first < 0 else "打%s、%s后可胡" % [Tiles.title(buttons[first].tile),Tiles.title(buttons[hovered].tile)]
	if Phone.active:
		_phone_waits(title,faces,total)
		return
	var rows := ceili(faces.size()/7.0)
	var y := 652 - (64 + rows*58)
	Ink.panel(self,Rect2(40,y,1350,64+rows*58),Ink.INK,Ink.GOLD)
	draw_line(Vector2(67,y+44),Vector2(1362,y+44),Ink.LINE,1,true)
	Art.label(self,font,Vector2(68,y+36),"%s　%d 种 · %d 张未见" % [title,faces.size(),total],22,Art.IVORY)
	Art.label(self,font,Vector2(1110,y+35),"按可见牌估算 · 番型举例",17,Art.DIM)
	for i in range(faces.size()):
		var face: int = faces[i]
		var pos := Vector2(68+i%7*186,y+52+i/7*58)
		if i%7:
			draw_line(pos-Vector2(13,-3),pos+Vector2(-13,42),Color(Ink.GOLD,0.3),1,true)
		Art.face(self,Rect2(pos,Vector2(33,46)),face)
		Art.label(self,font,pos+Vector2(40,17),"%s ×%d" % [Tiles.title(face),remaining[face]],17,Art.GOLD)
		Art.label(self,font,pos+Vector2(40,41),preview[face],15,Art.DIM)

func _phone_waits(title: String, faces: Array, total: int) -> void:
	var width := Phone.bounds().size.x-120
	var columns := maxi(6,floori(width/246))
	var rows := ceili(float(faces.size())/columns)
	var x := 60-Phone.extra
	var y := 619-(82+rows*82)
	Ink.panel(self,Rect2(x-25,y,width+50,619-y),Ink.INK,Ink.GOLD)
	Art.label(self,font,Vector2(x,y+44),"%s　%d 种 · %d 张未见" % [title,faces.size(),total],28,Art.IVORY)
	Art.label(self,font,Vector2(x+width-335,y+44),"按可见牌估算 · 番型举例",24,Art.DIM)
	draw_line(Vector2(x,y+61),Vector2(x+width,y+61),Ink.LINE,1,true)
	for i in range(faces.size()):
		var face: int = faces[i]
		var pos := Vector2(x+(i%columns)*width/columns,y+74+i/columns*82)
		Art.face(self,Rect2(pos,Vector2(49,66)),face)
		Art.label(self,font,pos+Vector2(60,25),"%s ×%d" % [Tiles.title(face),remaining[face]],25,Art.GOLD)
		Art.label(self,font,pos+Vector2(60,58),preview[face],22,Art.DIM,width/columns-62)
