extends "res://ui/menu_style.gd"

signal closed

const Store = preload("res://game/local_store.gd")
const Hex = preload("res://game/local_hex.gd")
const Cards = preload("res://game/augments.gd")
const Tiles = preload("res://game/tiles.gd")
const PAGE_SIZE := 6
const STANDARD_NAMES := [Store.PLAYER,"右家","对家","左家"]
const LOSS := Color("#efad92")
var store: Store
var account := {}
var records := []
var page := 0
var selected := 0
var hand_index := 0
var left := Rect2()
var right := Rect2()

func _ready() -> void:
	super()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_load_page(0)

func _load_page(index: int) -> void:
	account = store.profile()
	page = index
	records = [] if account.is_empty() else store.records(PAGE_SIZE,page*PAGE_SIZE)
	_select(0)

func _select(index: int) -> void:
	selected = index
	_view_hand(0)

func _view_hand(index: int) -> void:
	hand_index = index
	layout_phone()

func _close() -> void:
	hide()
	closed.emit()
	queue_free()

func _unhandled_key_input(event: InputEvent) -> void:
	if not Phone.active and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_close()

func layout_phone() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var safe := Phone.bounds().grow(-46)
	left = Rect2(safe.position.x,130,452+Phone.extra*0.5,724)
	right = Rect2(left.end.x+26,130,safe.end.x-left.end.x-26,724)
	queue_redraw()
	place(label(self,"本地战绩",44,Ink.PAPER),left.position.x+10,37,252,68)
	place(button(self,"返回主菜单",_close),right.end.x-207,29,207,74)
	if not account.is_empty():
		var text := "%s　·　本地积分 %d　·　已结算 %d 场" % [account.id,account.points,account.matches]
		place(label(self,text,28 if Phone.active else 23,Ink.GOLD),left.position.x+278,49,safe.size.x-520,58)
	if records.is_empty():
		var empty := store.error.is_empty()
		var title := "还没有战绩" if empty else "无法读取战绩"
		var note := "完成一局标准对战或一场海克斯对战后，可以在这里查看积分明细。" if empty else store.error
		_center(title,Rect2(120,342,1200,85),43,Ink.GOLD)
		_center(note,Rect2(120,441,1200,62),27,Ink.PAPER)
		if not empty:
			place(button(self,"重试",_load_page.bind(0)),600,551,240,79)
		return
	for index in range(records.size()):
		_record(index)
	var pages := ceili(float(account.matches)/PAGE_SIZE)
	var y := left.end.y-101
	var width := 132 if Phone.active else 120
	var previous := button(self,"上一页",_load_page.bind(page-1))
	var next := button(self,"下一页",_load_page.bind(page+1))
	place(previous,left.position.x+24,y,width,74)
	place(next,left.end.x-24-width,y,width,74)
	previous.disabled = page == 0
	next.disabled = page+1 == pages
	_center("%d / %d" % [page+1,pages],Rect2(left.get_center().x-65,y,130,74),24,Art.DIM)
	_detail(records[selected])

func _center(text: String, area: Rect2, pt: int, ink: Color) -> void:
	var line := label(self,text,pt,ink)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	place(line,area.position.x,area.position.y,area.size.x,area.size.y)

func _draw() -> void:
	draw_texture_rect(Ink.LAKE,Phone.screen,false,Color("#8ca7a8"))
	draw_rect(Phone.screen,Color("#051d28a6"))
	if records.is_empty():
		Ink.panel(self,Rect2(151,248,1138,449))
		Ink.rule(self,Vector2(720,308),236,Ink.LINE)
		return
	Ink.panel(self,left)
	Ink.panel(self,right)
	Ink.rule(self,Vector2(right.get_center().x,right.position.y+85),right.size.x/2-31,Ink.LINE)

func _mode(row: Dictionary) -> String:
	return "标准" if row.mode == Store.STANDARD else "海克斯 · %d 局" % row.hand_count

func _signed(amount: int) -> String:
	return "%+d" % amount if amount != 0 else "0"

func _color(amount: int) -> Color:
	return Ink.JADE if amount > 0 else (LOSS if amount < 0 else Art.DIM)

func _record(index: int) -> void:
	var row: Dictionary = records[index]
	var entry := button(self,"",_select.bind(index))
	entry.accessibility_name = "%s　%s　%s 分" % [row.settled_at,_mode(row),_signed(row.net)]
	place(entry,left.position.x+22,left.position.y+24+index*97,left.size.x-44,87)
	if index == selected:
		var active := Ink.skin("hover")
		active.border_color = Ink.GOLD
		active.set_border_width(SIDE_LEFT,5)
		entry.add_theme_stylebox_override("normal",active)
	var mode := label(entry,_mode(row),27 if Phone.active else 24,Ink.GOLD if index == selected else Ink.PAPER)
	place(mode,21,5,entry.size.x-152,40)
	place(label(entry,row.settled_at,22 if Phone.active else 19,Art.DIM),21,46,entry.size.x-136,37)
	var net := label(entry,_signed(row.net),34,_color(row.net))
	net.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	net.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	place(net,entry.size.x-153,0,131,87)

func _detail(row: Dictionary) -> void:
	var x := right.position.x+32
	var y := right.position.y+21
	var width := right.size.x-64
	var title := _mode(row)
	if row.mode == Store.HEX and row.hand_count < 5:
		title += " · 提前结束"
	place(label(self,title,30,Ink.PAPER),x,y,360,56)
	var points := label(self,"积分  %d → %d" % [row.balance-row.net,row.balance],27,Ink.GOLD)
	points.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	place(points,x+355,y+5,width-355,50)
	y += 85
	if row.mode == Store.HEX:
		var step := minf((width+12)/5,200)
		for i in range(row.history.size()):
			var net: int = row.history[i].delta[0]
			var tab := button(self,"第 %d 局\n%s 分" % [i+1,_signed(net)],_view_hand.bind(i))
			tab.add_theme_font_size_override("font_size",24 if Phone.active else 22)
			if i == hand_index:
				Ink.primary_button(tab)
			place(tab,x+step*i,y,step-12,83)
		y += 105
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	place(scroll,x,y,width,right.end.y-y-24)
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.add_theme_constant_override("separation",13)
	scroll.add_child(lines)
	var hand: Dictionary = row.history[hand_index]
	var names := (STANDARD_NAMES if row.mode == Store.STANDARD else Hex.NAMES).duplicate()
	var level := int(hand.get("bot_level",0))
	for seat in range(1,4):
		names[seat] = Store.Round.bot_name(names[seat],level)
	_line(lines,"人机难度　"+Store.Round.difficulty_name(level),Art.DIM)
	var winner := int(hand.winner)
	_line(lines,hand.result if winner < 0 else names[winner]+"　·　"+hand.result,Ink.GOLD,34)
	_line(lines,"四家各计 0 分" if winner < 0 else hand.payment,Art.IVORY)
	var scores := Control.new()
	scores.custom_minimum_size.y = 105
	scores.mouse_filter = MOUSE_FILTER_IGNORE
	scores.draw.connect(_draw_scores.bind(scores,hand,names))
	lines.add_child(scores)
	if winner >= 0:
		var tiles := Control.new()
		tiles.custom_minimum_size.y = 78
		tiles.mouse_filter = MOUSE_FILTER_IGNORE
		tiles.draw.connect(_draw_tiles.bind(tiles,hand))
		lines.add_child(tiles)
		var fans := HFlowContainer.new()
		fans.add_theme_constant_override("h_separation",21)
		lines.add_child(fans)
		var pt := 27 if Phone.active else 23
		label(fans,"番型",pt,Ink.GOLD)
		var keys := hand.details.keys() as Array
		keys.sort_custom(func(a,b): return hand.details[a] > hand.details[b])
		for key in keys:
			label(fans,"%s %d番" % [key,hand.details[key]],pt,Ink.PAPER)
		if not hand.substitutions.is_empty():
			var assigned := PackedStringArray()
			for face in hand.substitutions:
				assigned.append(Tiles.title(int(face)))
			_line(lines,"癞子%s作%s" % [Tiles.title(int(hand.wildcard)),"、".join(assigned)],Art.DIM)
	if row.mode == Store.HEX:
		_line(lines,"角色与海克斯" if hand.has("characters") else "本局海克斯",Ink.GOLD,29)
		for i in range(4):
			var titles := PackedStringArray()
			for id in hand.cards[i]:
				var fallback: String = Cards.CARDS.get(int(id),{}).get("title","已移除的扩展")
				titles.append(hand.get("card_titles",{}).get(str(int(id)),fallback))
			var owner: String = names[i]
			if hand.has("characters"):
				var hero: Dictionary = Hex.MatchState.Round.Characters.ROSTER.get(int(hand.characters[i]),{})
				owner += " · "+hero.get("name","未知角色")
			_line(lines,owner+"　·　"+"、".join(titles),Art.IVORY)

func _line(lines: VBoxContainer, text: String, ink: Color, pt := 23) -> void:
	var item := label(lines,text,pt,ink)
	item.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _draw_scores(area: Control, hand: Dictionary, names: Array) -> void:
	var w := area.size.x/4
	area.draw_rect(Rect2(Vector2.ZERO,area.size),Color("#041b20"))
	for seat in range(4):
		var wind: String = Tiles.WINDS[posmod(seat-int(hand.dealer),4)]
		var amount := int(hand.delta[seat])
		if seat > 0:
			area.draw_line(Vector2(seat*w,16),Vector2(seat*w,89),Art.LINE,1)
		Art.centered(area,font,Rect2(seat*w,7,w,42),wind+"  "+names[seat],25 if Phone.active else 22,Ink.PAPER)
		Art.centered(area,heading,Rect2(seat*w,47,w,49),_signed(amount),34,_color(amount))

func _draw_tiles(area: Control, hand: Dictionary) -> void:
	var concealed := Array(PackedInt32Array(hand.hand))
	concealed.erase(int(hand.tile))
	var groups := [concealed]
	var count := concealed.size()+1
	for meld in hand.melds:
		groups.append(meld.tiles)
		count += meld.tiles.size()
	groups.append([hand.tile])
	var step := minf(46,(area.size.x-12*(groups.size()-1))/count)
	var x := 0.0
	for group in groups:
		for tile in group:
			var rect := Rect2(x,6,step-3,(step-3)*1.4)
			Art.face(area,rect,int(tile))
			if int(tile) == int(hand.wildcard) and (group == concealed or group == groups.back()):
				Art.wildcard_corner(area,font,rect)
			x += step
		x += 12
