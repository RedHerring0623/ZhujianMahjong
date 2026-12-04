extends "res://ui/menu_style.gd"

signal play(action: Dictionary)
signal leave
const ListenPicker = preload("res://ui/listen_picker.gd")
var pointer_on_table := Vector2(-1,-1)
const ItemBar = preload("res://ui/item_bar.gd")
var item_bar: ItemBar
var selected_item := -1
const Round = preload("res://game/round.gd")
const Cards = preload("res://game/augments.gd")
const Tiles = preload("res://game/tiles.gd")
const Layout = preload("res://ui/table_layout.gd")
const HandTile = preload("res://ui/hand_tile.gd")
const Picker = preload("res://ui/win_picker.gd")
const Stargaze = preload("res://ui/stargaze.gd")
const CardPanel = preload("res://ui/augment_panel.gd")
const ACTIONS := {"pung":"碰","kong":"明杠","win":"胡","chow":"吃","added":"补杠","concealed":"暗杠"}
const Motion = preload("res://ui/table_motion.gd")
var motion := Motion.new()
var felt := preload("res://ui/table_felt.gd").new()
var pending_events := []
const Settlement = preload("res://ui/settlement.gd")
var settlement: Settlement
var settled_round := -1
var room := {}
var g: Dictionary
var selected := []
var pool_slot := -1
var bench_slot := -1
var controls := Control.new()
var picking_win := false
var claim_index := -1

func _ready() -> void:
	super()
	add_child(controls)
	controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(motion)
	motion.font = font
	update_room(room)

func update_room(value: Dictionary) -> void:
	if not g.is_empty() and room.rev == value.rev:
		room = value
		return
	var first := g.is_empty()
	var same_decision: bool = not first and room.game.has("input_rev") and room.game.input_rev == value.game.get("input_rev")
	var previous_rev := int(room.rev)
	var bench_changed: bool = room.game.get("bench",[]) != value.game.get("bench",[])
	room = value
	if is_instance_valid(settlement) and (room.game.stage == "draft" or settled_round != int(room.game.number)):
		_close_settlement()
	if room.game.stage == "draft" or (not first and g.number != room.game.number):
		motion.reset()
		pending_events.clear()
	if not first:
		for event in room.game.get("events", []):
			if int(event.rev) > previous_rev and event.board.number == room.game.number:
				pending_events.append(event)
	if motion.kind() != Motion.Kind.IDLE:
		if bench_changed:
			refresh()
		return
	if not pending_events.is_empty():
		_play_next()
		return
	g = room.game
	if same_decision and g.stage == "play":
		return
	_reset_controls()

func _reset_controls() -> void:
	selected.clear()
	pool_slot = -1
	bench_slot = -1
	picking_win = false
	refresh()

func _process(delta: float) -> void:
	if is_instance_valid(settlement):
		settlement.advance(delta)
	if motion.kind() == Motion.Kind.DEAL and motion.elapsed < Motion.SORT_START:
		queue_redraw()
	if not get_viewport().gui_is_dragging() and motion.advance(delta):
		_play_next()

func _relative(seat: int) -> int:
	return posmod(seat-int(g.seat),4)

func _cards(board: Dictionary) -> PackedInt32Array:
	return PackedInt32Array(board.get("cards",[board.get("card",-1)]))

func _live_bench(board: Dictionary) -> Array:
	var live: Dictionary = room.game
	if live.stage == "play" and board.number == live.number:
		return live.get("bench",[])
	return []

func _reserved_in_hand(board: Dictionary) -> Array:
	# Each replay frame has its own tile faces. A withdrawn slot is free immediately.
	var slots: Array = board.get("bench",[]).duplicate()
	var live := _live_bench(board)
	for i in range(mini(slots.size(),live.size())):
		if live[i] < 0:
			slots[i] = -1
	return slots

func _right(board: Dictionary) -> Array:
	if board.hand.count(board.drawn) <= _reserved_in_hand(board).count(board.drawn):
		return []
	return Layout.right_draws(board.hand, board.drawn, board.get("pair", []), board.get("supplement_for_pair", false),
		board.drawn != board.wildcard or _cards(board).has(Cards.Id.HEROIC))

func _hand_order(board: Dictionary) -> Array:
	var order := Layout.hand_order(board.hand, board.wildcard, _right(board))
	for tile in _reserved_in_hand(board):
		for i in range(order.size()):
			if board.hand[order[i]] == tile:
				order.remove_at(i)
				break
	return order

func _flags(values: Array) -> PackedByteArray:
	var locks: Array = g.locks.duplicate()
	var flags := PackedByteArray()
	for face in values:
		flags.append(int(locks.has(face)))
		locks.erase(face)
	return flags

func _play_next() -> void:
	if pending_events.is_empty():
		g = room.game
		_reset_controls()
		return
	var previous := g
	var event: Dictionary = pending_events.pop_front()
	g = event.board
	var owner := int(event.owner)
	var seat := _relative(owner)
	motion.wildcard = g.wildcard
	match event.kind:
		"deal":
			var revealed := {}
			for i in range(4):
				if not g.revealed[i].is_empty():
					revealed[_relative(i)] = g.revealed[i]
			motion.deal(g.hand, _relative(g.dealer), _flags(g.hand), revealed)
		"draw":
			var right := _right(g)
			var values: Array = g.revealed[owner].duplicate()
			if seat == 0:
				values = _hand_order(g).map(func(i): return g.hand[i])
			var count := values.size() if seat == 0 else int(g.counts[owner])
			var indices := range(count-int(event.count), count)
			if not values.is_empty():
				indices.clear()
				for tile in event.tiles:
					for i in range(count-1,-1,-1):
						if values[i] == tile and not indices.has(i):
							indices.append(i)
							break
			motion.draw_tiles(seat,values,count,indices,right.size(),_flags(values))
		"discard":
			var count: int = g.rivers[owner].size()
			var throws := []
			var used := []
			for tile in event.tiles:
				var old_count: int = int(g.counts[owner]) + event.tiles.size()
				var source := Layout.back_slot(seat,old_count-1,old_count)
				var visible: bool = seat == 0 or not g.revealed[owner].is_empty()
				if visible and previous.stage == "play":
					var values: Array = previous.hand if seat == 0 else previous.revealed[owner]
					var right := _right(previous) if seat == 0 else []
					var order := _hand_order(previous) if seat == 0 else range(values.size())
					for i in range(order.size()-1,-1,-1):
						if values[order[i]] == tile and not used.has(i):
							used.append(i)
							source = Layout.hand_slot(i,order.size(),right.size()) if seat == 0 else Layout.revealed_slot(seat,i,old_count)
							break
				var index: int = count - event.tiles.size() + throws.size()
				throws.append({"tile":tile,"source":source,"target":Layout.river_slot(seat,index,count),"from_player":visible,"locked":false})
			var first: Dictionary = throws[0]
			motion.discard(first.tile, first.source, first.target, first.from_player, false, throws[1] if throws.size()==2 else {})
		"meld":
			var groups: Array = g.melds[owner]
			var meld: Dictionary = groups[int(event.index)]
			motion.show_meld(seat,event.index,room.members[owner].name+" · "+ACTIONS[meld.kind],meld,Layout.meld_slot(seat,groups,event.index))
		"augment":
			var caption := str(event.caption) if seat == 0 else str(room.members[owner].name)+" · "+str(event.caption)
			motion.show_augment(int(event.id),caption,event.before,event.after)
	_reset_controls()

func send(op: String, value := -1, extra := -1, tiles := []) -> void:
	play.emit({"op":op,"value":value,"extra":extra,"tiles":tiles})

func refresh() -> void:
	item_bar = null
	for n in controls.get_children():
		controls.remove_child(n)
		n.queue_free()
	motion.marker = Rect2()
	var latest := int(g.get("last_river_seat",-1))
	if g.stage == "play" and latest >= 0 and motion.kind() == Motion.Kind.IDLE:
		var count: int = g.rivers[latest].size()
		if count > 0:
			motion.marker = Layout.river_slot(_relative(latest),count-1,count)
	motion.queue_redraw()
	queue_redraw()
	match g.stage:
		"draft": draft_controls()
		"play": table_controls()
		_: score_controls()
	_update_hover()

func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		pointer_on_table = make_input_local(event).position
		_update_hover()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		pointer_on_table = Vector2(-1,-1)
		_update_hover()

func _update_hover() -> void:
	var face := -1
	if g.get("stage") == "play" and not picking_win:
		for child in controls.get_children():
			if child is ListenPicker:
				face = child.face_at(pointer_on_table)
				break
			if child is HandTile and child.visible and child.has_meta("hand_tile") and child.get_rect().has_point(pointer_on_table):
				face = child.tile
				break
	if face != motion.hovered_face:
		motion.hovered_face = face
		motion.queue_redraw()
		queue_redraw()

func _draw() -> void:
	if g.is_empty(): return
	Art.label(self,heading,Vector2(56,68),"竹间麻将",38,Art.IVORY)
	Art.label(self,font,Vector2(265,64),"房间 %s    /    第 %d / %d 局" % [room.code,g.number,g.get("total_hands",3)],22,Art.DIM)
	if g.stage != "play": return
	var titles := PackedStringArray()
	for card in _cards(g):
		titles.append(Cards.CARDS[card].title)
	Art.label(self,font,Vector2(620,45),"已选海克斯　" + " · ".join(titles),18,Art.GOLD,505)
	var progress := PackedStringArray()
	if _cards(g).has(Cards.Id.LAST_DANCE):
		progress.append("已停摸" if g.get("dance_finished",false) else "最后一舞 %d / 8 摸" % g.get("active_draws",0))
	if _cards(g).has(Cards.Id.SOLO) or _cards(g).has(Cards.Id.GLUTTON):
		progress.append("累计 +%d 番" % g.get("bonus",0))
	Art.label(self,font,Vector2(620,72),"　".join(progress),16,Art.DIM)
	Art.face(self,Rect2(1132,24,32,43),g.wildcard)
	Art.label(self,font,Vector2(1179,58),"癞子 · "+Tiles.title(g.wildcard),20,Art.IVORY)
	felt.paint(self,font,g.wall,_relative(g.dealer),_relative(g.actor))
	for abs_seat in range(4):
		var rel := posmod(abs_seat-int(g.seat),4)
		var p: Dictionary = room.members[abs_seat]
		var wind: String = Tiles.WINDS[posmod(abs_seat-int(g.dealer),4)]
		var title := "%s  %s  %d 分 · %d 花" % [wind,p.name,g.scores[abs_seat],g.flowers[abs_seat].size()]
		if rel != 0:
			var pos: Vector2 = Layout.SEAT_POS[rel]
			Art.centered(self,font,Rect2(pos-Vector2(140,17),Vector2(280,34)),title,18,Art.GOLD if g.actor==abs_seat else Art.IVORY)
			var revealed: Array = g.revealed[abs_seat] if g.has("revealed") else []
			for i in range(g.counts[abs_seat]):
				if motion.kind() == Motion.Kind.DEAL or (motion.kind() == Motion.Kind.DRAW and rel == motion.queue[0].seat and i in motion.queue[0].indices):
					continue
				if revealed.is_empty():
					Art.back(self,Layout.back_slot(rel,i,g.counts[abs_seat]))
				else:
					Art.public_face(self,Layout.revealed_slot(rel,i,revealed.size()),revealed[i],motion.hovered_face)
		else:
			Art.label(self,font,Vector2(55,686),title,20,Art.IVORY)
		var groups: Array = g.melds[abs_seat]
		for i in range(groups.size()):
			if motion.kind() == Motion.Kind.MELD and rel == motion.queue[0].seat and i == motion.queue[0].index:
				continue
			var slot := Layout.meld_slot(rel,groups,i)
			Art.meld_faces(self,slot.position,slot.size,groups[i].tiles,groups[i].kind=="concealed",motion.hovered_face)
		var river: Array = g.rivers[abs_seat]
		for i in range(river.size()):
			if motion.kind() == Motion.Kind.DISCARD and abs_seat == g.last_river_seat and i >= river.size() - (1 if motion.queue[0].companion.is_empty() else 2):
				continue
			Art.public_face(self,Layout.river_slot(rel,i,river.size()),river[i],motion.hovered_face)
	Art.label(self,font,Vector2(75,623),g.last,19,Art.DIM)
	Art.label(self,font,Vector2(896,623),hint(),21,Art.GOLD,455,HORIZONTAL_ALIGNMENT_RIGHT)

func hint() -> String:
	match motion.kind():
		Motion.Kind.DEAL: return "发牌中" if motion.elapsed < Motion.SORT_START else "理牌中"
		Motion.Kind.DRAW: return "摸牌中"
		Motion.Kind.DISCARD: return "出牌中"
		Motion.Kind.MELD: return "亮牌中"
		Motion.Kind.AUGMENT: return "海克斯生效"
	if bench_slot >= 0: return "选择放入备战席的手牌"
	if not g.claims.is_empty(): return "请选择应牌方式"
	if g.get("listening",false): return "已听牌 · 可自摸或跳过" if g.get("win",false) else "已听牌 · 等待胡牌"
	if g.phase == Round.Phase.CLAIM: return "等待其他玩家应牌"
	if g.actor != g.seat: return "等待 "+str(room.members[g.actor].name)+" 操作"
	match int(g.phase):
		Round.Phase.REFORGE: return "点选最多七张手牌，再确认变形"
		Round.Phase.CONVERT: return "点击手牌或备战席的牌变为癞子" if _cards(g).has(Cards.Id.PANDORA) else "选择一张手牌变为癞子"
		Round.Phase.EXCHANGE: return "选择一张摸牌" if g.needs_draw else ("点击要换出的手牌" if pool_slot>=0 else "拖动手牌与换牌区的牌交换，或点击选牌")
		Round.Phase.STARGAZE: return "观星 · 排列牌墙顶"
	if not g.get("pair", []).is_empty():
		return "点选两张手牌，一起打出" if g.get("supplement_for_pair", false) else "摸入%s、%s · 选两张打出" % [Tiles.title(g.pair[0]), Tiles.title(g.pair[1])]
	return "轮到你出牌"

func draft_controls() -> void:
	var panel := CardPanel.new()
	panel.online = true
	panel.offers = g.offers
	panel.ready_count = g.ready
	panel.hand_number = g.number
	for card in g.get("cards",[]):
		panel.owned_titles.append(Cards.CARDS[int(card)].title)
	panel.font = font
	panel.chosen.connect(func(id): send("pick",id))
	controls.add_child(panel)

func tile_button(index: int, tile: int, rect: Rect2, callback: Callable, enabled: bool, locked := false) -> HandTile:
	var b := HandTile.new()
	b.tile = tile
	b.is_wildcard = tile == g.get("wildcard",-1)
	b.recommended = enabled and PackedInt32Array(g.get("recommended",[])).has(tile)
	b.locked = locked
	b.playable = enabled
	b.disabled = not enabled
	if selected.has(index):
		rect.position.y -= 17
	b.position = rect.position-Vector2(0,7)
	b.size = rect.size+Vector2(0,15)
	b.tooltip_text = Tiles.title(tile)
	if enabled:
		b.pressed.connect(callback)
	controls.add_child(b)
	return b

func toggle(index: int, limit: int) -> void:
	if selected.has(index): selected.erase(index)
	elif selected.size()<limit: selected.append(index)
	refresh()

func _claim_button(actions: Control, caption: String, choice: Dictionary, callback: Callable) -> void:
	var b := button(actions,caption,callback)
	var faces := Art.claim_tiles(choice,g.offered)
	if not faces.is_empty():
		var width := font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x
		b.add_theme_font_size_override("font_size",18)
		b.custom_minimum_size.x = width + 36 + faces.size()*26
		Art.add_claim_preview(b,faces)

func _make_items(can_use: bool) -> void:
	var items := Array(_cards(g)).filter(func(card): return Cards.ITEMS.has(card))
	if items.is_empty():
		return
	if selected_item not in items:
		selected_item = items[0]
	item_bar = ItemBar.new()
	var wait := int(g.get("item_waits",{}).get(str(selected_item),g.get("item_wait",0)))
	item_bar.configure(selected_item,wait,can_use)
	item_bar.used.connect(func(source,target): play.emit({"op":"item","card":selected_item,"value":source,"extra":target}))
	if items.size() > 1:
		var selector := OptionButton.new()
		for id in items:
			selector.add_item(Cards.ITEMS[id],id)
		selector.select(items.find(selected_item))
		selector.item_selected.connect(func(i): selected_item = items[i]; refresh())
		item_bar.add_child(selector)
		item_bar.move_child(selector,1)
	controls.add_child(item_bar)
	place(item_bar,265,854,955,42)

func table_controls() -> void:
	if _cards(g).has(Cards.Id.PANDORA):
		_make_bench()
	if motion.kind() != Motion.Kind.IDLE:
		if motion.kind() != Motion.Kind.DEAL and not (motion.kind() == Motion.Kind.DRAW and motion.queue[0].seat == 0):
			_make_hand(false)
		_make_items(false)
		return
	var card_info := Control.new()
	var rules := PackedStringArray()
	for card in _cards(g):
		rules.append(Cards.CARDS[card].title + "　" + Cards.rule(card))
	card_info.tooltip_text = "\n".join(rules)
	controls.add_child(card_info)
	place(card_info,615,12,510,62)
	if not room.game.has("events"):
		place(label(controls,"此服务器未提供回合动画，请更新联机服务端。",17,Art.GOLD),270,710,770,36)
	if picking_win:
		win_picker()
		return
	var actions := HFlowContainer.new()
	actions.alignment = FlowContainer.ALIGNMENT_END
	controls.add_child(actions)
	place(actions,440,545 if g.claims.size() > 5 else 653,924,105)
	var own: bool = g.actor == g.seat
	if own and not g.get("preview", []).is_empty():
		var stars := Stargaze.new()
		stars.tiles = g.preview
		stars.wildcard = g.wildcard
		stars.confirmed.connect(func(indices): send("stargaze",-1,-1,indices))
		controls.add_child(stars)
	if own and not g.get("listening",false) and not g.get("pair", []).is_empty():
		var submit := button(actions,"打出两张（%d/2）" % selected.size(),send.bind("discard_pair",-1,-1,selected.map(func(i): return int(g.hand[i]))))
		submit.disabled = selected.size() != 2
	if own and g.phase == Round.Phase.EXCHANGE:
		var strip := Control.new()
		controls.add_child(strip)
		place(strip,180,745,1205,119)
		_bind_exchange_drag(strip,false,-1)
	_make_hand(true)
	_make_items(own and not g.get("listening",false) and g.phase == Round.Phase.DISCARD)
	if not g.get("listen_discards",[]).is_empty():
		button(actions,"听牌",_open_listen)
	if g.win and g.get("listening",false):
		button(actions,"跳过自摸",send.bind("skip_win"))
	if g.win: button(actions,"自摸胡牌",choose_win.bind(-1))
	for i in range(g.kongs.size()):
		var kong: Dictionary = g.kongs[i]
		_claim_button(actions,ACTIONS[kong.kind],kong,send.bind("kong",i))
	for i in range(g.claims.size()):
		var claim: Dictionary = g.claims[i]
		var caption: String = ACTIONS[claim.kind]
		if claim.kind == "chow": caption += " "+Tiles.title(claim.first)+"起"
		if claim.has("tile"): caption += " "+Tiles.title(claim.tile)
		_claim_button(actions,caption,claim,choose_win.bind(i) if claim.kind=="win" else send.bind("claim",i))
	if not g.claims.is_empty(): button(actions,"过",send.bind("claim",-1))
	if own and g.phase == Round.Phase.REFORGE:
		button(actions,"确认变形（%d）" % selected.size(),send.bind("reforge",-1,-1,selected.map(func(i):return int(g.hand[i]))))
	if own and g.phase == Round.Phase.EXCHANGE:
		var panel := Panel.new()
		controls.add_child(panel)
		place(panel,125,320,1190,117)
		var width := minf(53,1120.0/maxi(1,g.pool.size()))
		for i in range(g.pool.size()):
			var rect := Rect2(720-g.pool.size()*width/2+i*width,346-12*int(i==pool_slot),width-3,67)
			var b := tile_button(-1,g.pool[i],rect,pool_click.bind(i),true)
			_bind_exchange_drag(b,true,i)
		button(actions,"完成交换",send.bind("finish_exchange")).disabled = g.needs_draw

func _open_listen() -> void:
	var picker := ListenPicker.new()
	controls.add_child(picker)
	picker.start(g,g.listen_discards,_right(g),font,func(tiles): send("listen",-1,-1,tiles))
	_update_hover()

func _make_hand(interactive: bool) -> void:
	var right := _right(g)
	var order := _hand_order(g)
	var locks := Array(PackedInt32Array(g.locks))
	for i in range(order.size()):
		var idx: int = order[i]
		var face: int = g.hand[idx]
		var locked := locks.has(face)
		locks.erase(face)
		var enabled: bool = interactive and not g.get("listening",false) and (bench_slot>=0 or (g.actor == g.seat and (int(g.phase) in [Round.Phase.REFORGE,Round.Phase.CONVERT,Round.Phase.EXCHANGE] or (g.phase==Round.Phase.DISCARD and (not locked or g.meld_discard)))))
		var b := tile_button(idx,face,Layout.hand_slot(i,order.size(),right.size()),hand_click.bind(idx,locked),enabled,locked)
		b.set_meta("hand_tile",true)
		if interactive and g.actor == g.seat and g.phase == Round.Phase.EXCHANGE:
			_bind_exchange_drag(b,false,idx)
		elif _cards(g).has(Cards.Id.PANDORA):
			if interactive and _bench_enabled():
				b.disabled = false
			_bind_bench_drag(b,face,-1)

func _bind_exchange_drag(control: Control, pool: bool, index: int) -> void:
	var start := Callable()
	if index >= 0:
		start = func(_pos):
			var preview := HandTile.new()
			preview.tile = g.pool[index] if pool else g.hand[index]
			preview.is_wildcard = preview.tile == g.wildcard
			preview.size = Vector2(56,82)
			control.set_drag_preview(preview)
			return {"exchange_pool":pool,"index":index}
	var allowed := func(_pos, payload):
		if not pool and _is_bench_return(payload):
			return true
		if motion.kind() != Motion.Kind.IDLE or g.phase != Round.Phase.EXCHANGE or g.actor != g.seat:
			return false
		if not (payload is Dictionary and payload.has_all(["exchange_pool","index"])) or payload.exchange_pool == pool:
			return false
		return not pool if g.needs_draw else index >= 0
	control.set_drag_forwarding(start,allowed,func(pos,payload):
		if allowed.call(pos,payload):
			if _is_bench_return(payload):
				send("bench",payload.bench_slot,-1)
				return
			var pool_index: int = index if pool else payload.index
			var hand_index: int = payload.index if pool else index
			send("swap",pool_index,-1 if g.needs_draw else hand_index))

func _bench_enabled() -> bool:
	return _cards(g).has(Cards.Id.PANDORA) and not g.get("listening",false) and not picking_win and motion.kind() == Motion.Kind.IDLE and int(g.phase) in [Round.Phase.DISCARD,Round.Phase.CLAIM]

func _make_bench() -> void:
	place(label(controls,"备战席",16,Art.DIM),40,730,134,30)
	var enabled := _bench_enabled()
	var strip := Control.new()
	controls.add_child(strip)
	place(strip,180,745,1205,119)
	_bind_bench_drag(strip,-1,-1)
	var slots := _live_bench(g)
	if slots.is_empty():
		slots = g.get("bench",[-1,-1])
	for i in range(slots.size()):
		var face: int = slots[i]
		var b := button(controls,"选牌" if bench_slot == i else "＋",bench_click.bind(i))
		place(b,41+i*66,765,58,81)
		b.disabled = not enabled if face < 0 else not _can_return_bench(i,face)
		b.tooltip_text = "点击变为癞子，拖回手牌可取回" if _choosing_conversion() and face >= 0 else "手牌拖入或点选放入。点槽或拖回手牌可取回。"
		if face >= 0:
			b.text = ""
			b.draw.connect(func():
				var area := Rect2(3,3,52,70)
				Art.face(b,area,face)
				if face == g.wildcard:
					Art.wildcard_corner(b,font,area))
		if not b.disabled:
			_bind_bench_drag(b,face,i)

func _choosing_conversion() -> bool:
	return g.actor == g.seat and g.phase == Round.Phase.CONVERT and motion.kind() == Motion.Kind.IDLE

func _can_return_bench(slot: int, face: int) -> bool:
	var slots := _live_bench(g)
	return slot >= 0 and slot < slots.size() and face >= 0 and slots[slot] == face

func _is_bench_return(payload: Variant) -> bool:
	return payload is Dictionary and payload.has_all(["bench_slot","face"]) and _can_return_bench(payload.bench_slot,payload.face)

func _bind_bench_drag(control: Control, face: int, slot: int) -> void:
	var start := Callable()
	if face >= 0 and (slot >= 0 or _bench_enabled()):
		start = func(_pos):
			var preview := HandTile.new()
			preview.tile = face
			preview.is_wildcard = face == g.wildcard
			preview.size = Vector2(56,82)
			control.set_drag_preview(preview)
			return {"bench_slot":slot,"face":face}
	var allowed := func(_pos, payload):
		if slot < 0:
			return _is_bench_return(payload)
		return _bench_enabled() and payload is Dictionary and payload.has_all(["bench_slot","face"]) and payload.bench_slot < 0
	control.set_drag_forwarding(start,allowed,func(pos,payload):
		if allowed.call(pos,payload):
			send("bench",payload.bench_slot if slot < 0 else slot,-1 if slot < 0 else payload.face))

func bench_click(i: int) -> void:
	var slots := _live_bench(g)
	if i < 0 or i >= slots.size():
		return
	if slots[i] >= 0:
		if _choosing_conversion():
			send("convert",int(slots[i]),i)
		else:
			send("bench",i,-1)
	elif _bench_enabled():
		bench_slot = -1 if bench_slot==i else i
		refresh()

func pool_click(i: int) -> void:
	if g.needs_draw:
		send("swap",i)
	else:
		pool_slot = i
		refresh()

func hand_click(idx: int, locked: bool) -> void:
	var face: int = g.hand[idx]
	if is_instance_valid(item_bar) and item_bar.active:
		item_bar.select_tile(idx, face, g.wildcard)
		return
	if bench_slot>=0: send("bench",bench_slot,face)
	elif g.phase==Round.Phase.REFORGE: toggle(idx,7)
	elif g.phase == Round.Phase.EXCHANGE:
		if pool_slot >= 0 and not g.needs_draw:
			send("swap",pool_slot,idx)
	elif g.phase==Round.Phase.CONVERT: send("convert",face)
	elif not g.get("pair", []).is_empty(): toggle(idx,2)
	else: send("discard",face,int(locked))

func win_options() -> Array:
	if claim_index >= 0 and g.has("claim_options"):
		return g.claim_options.get(str(claim_index), [])
	return g.options

func choose_win(index: int) -> void:
	claim_index = index
	if win_options().is_empty():
		confirm_win(-1)
	else:
		picking_win = true
		refresh()

func confirm_win(option: int) -> void:
	if claim_index<0: send("win",option)
	else: send("claim",claim_index,option)

func win_picker() -> void:
	var picker := Picker.new()
	picker.font = font
	picker.heading = heading
	picker.options = win_options()
	picker.wildcard = g.wildcard
	picker.winning_tile = g.drawn if claim_index<0 else g.claims[claim_index].get("tile",g.offered)
	picker.method = "自摸" if claim_index<0 else "点胡"
	controls.add_child(picker)
	place(button(controls,"返回牌桌",func(): picking_win=false; refresh()),845,698,170,52)
	var confirm := button(controls,"按此牌型胡牌",func(): confirm_win(picker.selected))
	place(confirm,1033,698,225,52)
	picker.selection_changed.connect(func(ok): confirm.disabled=not ok)

func _show_settlement() -> void:
	var last: Dictionary = g.history.back()
	var data: Dictionary = g.settlement
	var result := Round.new()
	result.winner = last.winner
	result.winning_tile = last.tile
	result.payment = last.payment
	result.number = g.number
	result.dealer = data.dealer
	result.turn = data.turn
	result.rob_kong = data.rob_kong
	result.wildcard = data.wildcard
	result.scores = g.scores
	result.opening_scores = data.opening_scores
	result.winning_score = data.score
	if result.winner >= 0:
		result.hands[result.winner] = last.hand
		result.melds[result.winner] = data.melds
	settled_round = g.number
	settlement = Settlement.new()
	settlement.game = result
	settlement.seat_titles = room.members.map(func(member): return member.name)
	settlement.font = font
	settlement.heading = heading
	add_child(settlement)
	var next := button(settlement,"跳过动画",func():
		if settlement.finished():
			_close_settlement()
			refresh()
		else:
			settlement.finish())
	settlement.completed.connect(func(): next.text = "下一步")
	place(next,1020,811,180,48)

func _close_settlement() -> void:
	remove_child(settlement)
	settlement.queue_free()
	settlement = null

func score_controls() -> void:
	if g.has("settlement") and settled_round != int(g.number):
		_show_settlement()
	if is_instance_valid(settlement):
		return
	var final_hand: bool = g.stage=="finished"
	place(label(controls,"%d 局总决算" % g.get("total_hands",3) if final_hand else "第 %d 局结算" % g.number,40),95,120,820,66)
	var pool_titles := PackedStringArray()
	for card in g.get("cards",[]):
		pool_titles.append(Cards.CARDS[int(card)].title)
	place(label(controls,"已选海克斯　" + " · ".join(pool_titles),18,Art.GOLD),100,178,1230,32)
	for i in range(4):
		var x := 100+326*i
		place(label(controls,room.members[i].name,25),x,210,294,45)
		place(label(controls,"%+d 分" % g.scores[i],36,Art.GOLD),x,267,294,55)
		if final_hand and not room.members[i].get("is_bot", false):
			place(label(controls,"账户积分  %d" % room.members[i].points,19,Art.DIM),x,329,294,36)
	for i in range(g.history.size()):
		var row: Dictionary = g.history[i]
		var deltas := PackedStringArray()
		for value in row.delta: deltas.append("%+d" % value)
		var who: String = "" if row.winner<0 else room.members[row.winner].name+"　"
		place(label(controls,"第 %d 局　%s%s　　%s" % [i+1,who,row.result,"  /  ".join(deltas)],22),100,370+41*i,1240,40)
	var last: Dictionary = g.history.back()
	var details := []
	for k in last.details: details.append("%s %d番" % [k,last.details[k]])
	var summary := label(controls,str(last.payment)+"　"+" · ".join(details),18,Art.DIM)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	place(summary,100,580,1230,69)
	if final_hand:
		place(button(controls,"返回大厅",func(): leave.emit()),1040,735,275,56)
	elif g.confirmed:
		place(label(controls,"等待其他玩家继续  %d / 4" % g.ready),90,732,640,55)
	else:
		if not g.carry.is_empty():
			place(label(controls,"路径依赖 · 选五张带入下局，或直接跳过",20),100,654,890,44)
			for i in range(g.carry.size()):
				tile_button(i,g.carry[i],Rect2(95+i*62,724,56,78),toggle.bind(i,5),true)
		var text := "继续下一局" if g.carry.is_empty() else ("跳过留牌" if selected.is_empty() else "带入五张")
		var next := button(controls,text,send.bind("next",-1,-1,selected.map(func(i):return int(g.carry[i]))))
		place(next,1040,655,275,55)
		next.disabled = not selected.is_empty() and selected.size()!=5
