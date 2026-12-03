extends "res://ui/menu_style.gd"

signal play(action: Dictionary)
signal leave
const ItemBar = preload("res://ui/item_bar.gd")
var item_bar: ItemBar
const Round = preload("res://game/round.gd")
const Cards = preload("res://game/augments.gd")
const Tiles = preload("res://game/tiles.gd")
const Layout = preload("res://ui/table_layout.gd")
const HandTile = preload("res://ui/hand_tile.gd")
const Picker = preload("res://ui/win_picker.gd")
const Stargaze = preload("res://ui/stargaze.gd")
const CardPanel = preload("res://ui/augment_panel.gd")
const ACTIONS := {"pung":"碰","kong":"明杠","win":"胡","chow":"吃","added":"补杠","concealed":"暗杠"}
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
	update_room(room)

func update_room(value: Dictionary) -> void:
	if not g.is_empty() and room.rev == value.rev:
		room = value
		return
	var same_decision: bool = not g.is_empty() and g.has("input_rev") and g.input_rev == value.game.get("input_rev")
	room = value
	g = room.game
	if same_decision:
		if g.stage != "play":
			refresh()
		return
	selected.clear()
	pool_slot = -1
	bench_slot = -1
	picking_win = false
	refresh()

func send(op: String, value := -1, extra := -1, tiles := []) -> void:
	play.emit({"op":op,"value":value,"extra":extra,"tiles":tiles})

func refresh() -> void:
	item_bar = null
	for n in controls.get_children():
		controls.remove_child(n)
		n.queue_free()
	queue_redraw()
	match g.stage:
		"draft": draft_controls()
		"play": table_controls()
		_: score_controls()

func _draw() -> void:
	if g.is_empty(): return
	Art.label(self,heading,Vector2(56,68),"竹间麻将",38,Art.IVORY)
	Art.label(self,font,Vector2(265,64),"房间 %s    /    第 %d 局，共三局" % [room.code,g.number],22,Art.DIM)
	if g.stage != "play": return
	Art.label(self,font,Vector2(775,64),Cards.CARDS[int(g.card)].title,21,Art.GOLD)
	if g.card in [Cards.Id.SOLO, Cards.Id.GLUTTON]:
		Art.label(self,font,Vector2(925,64),"累计 +%d 番" % g.get("bonus",0),19,Art.GOLD)
	Art.face(self,Rect2(1132,24,32,43),g.wildcard)
	Art.label(self,font,Vector2(1179,58),"癞子 · "+Tiles.title(g.wildcard),20,Art.IVORY)
	Art.box(self,Rect2(42,94,1356,552),Color("#19483c"),22,Art.LINE)
	draw_circle(Vector2(720,375),70,Color("#153d34"),true,-1,true)
	Art.centered(self,font,Rect2(665,324,110,70),str(int(g.wall)),48,Art.IVORY)
	Art.centered(self,font,Rect2(654,391,132,30),"牌墙余张",17,Art.GOLD)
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
				if revealed.is_empty():
					Art.back(self,Layout.back_slot(rel,i,g.counts[abs_seat]))
				else:
					Art.face(self,Layout.revealed_slot(rel,i,revealed.size()),revealed[i])
		else:
			Art.label(self,font,Vector2(55,686),title,20,Art.IVORY)
		var groups: Array = g.melds[abs_seat]
		for i in range(groups.size()):
			var slot := Layout.meld_slot(rel,groups,i)
			Art.meld_faces(self,slot.position,slot.size,groups[i].tiles,groups[i].kind=="concealed")
		var river: Array = g.rivers[abs_seat]
		for i in range(river.size()):
			Art.face(self,Layout.river_slot(rel,i,river.size()),river[i])
	Art.label(self,font,Vector2(75,623),g.last,19,Art.DIM)
	Art.label(self,font,Vector2(896,623),hint(),21,Art.GOLD,455,HORIZONTAL_ALIGNMENT_RIGHT)

func hint() -> String:
	if not g.claims.is_empty(): return "请选择应牌方式"
	if g.phase == Round.Phase.CLAIM: return "等待其他玩家应牌"
	if g.actor != g.seat: return "等待 "+str(room.members[g.actor].name)+" 操作"
	if bench_slot >= 0: return "选择放入备战席的手牌"
	match int(g.phase):
		Round.Phase.REFORGE: return "点选最多七张手牌，再确认变形"
		Round.Phase.CONVERT: return "选择一张手牌变为癞子"
		Round.Phase.EXCHANGE: return "选择一张摸牌" if g.needs_draw else ("点击要换出的手牌" if pool_slot>=0 else "选择换牌区的一张牌")
		Round.Phase.STARGAZE: return "观星 · 排列牌墙顶"
	if not g.get("pair", []).is_empty():
		return "点选两张手牌，一起打出" if g.get("supplement_for_pair", false) else "摸入%s、%s · 选两张打出" % [Tiles.title(g.pair[0]), Tiles.title(g.pair[1])]
	return "轮到你出牌"

func draft_controls() -> void:
	place(label(controls,"选择本局海克斯",42),120,156,800,68)
	place(label(controls,"已选择  %d / 4" % g.ready,23,Art.DIM),124,238,460,46)
	for i in range(g.offers.size()):
		var card: int = g.offers[i]
		var x := 125+408*i
		var icon := TextureRect.new()
		icon.texture = CardPanel.ICONS[card]
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		controls.add_child(icon)
		place(icon,x+95,298,160,160)
		place(label(controls,Cards.CARDS[card].title,27,Art.GOLD),x,478,350,56)
		var desc := label(controls,Cards.rule(card),19)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		place(desc,x,539,346,129)
		place(button(controls,"选择这张",send.bind("pick",card)),x,690,346,56)
	if g.offers.is_empty():
		place(label(controls,"已选好，等待其他玩家…",28),515,430,630,75)

func tile_button(index: int, tile: int, rect: Rect2, callback: Callable, enabled: bool, locked := false) -> void:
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
	b.pressed.connect(callback)
	controls.add_child(b)

func toggle(index: int, limit: int) -> void:
	if selected.has(index): selected.erase(index)
	elif selected.size()<limit: selected.append(index)
	refresh()

func table_controls() -> void:
	if picking_win:
		win_picker()
		return
	var actions := HFlowContainer.new()
	actions.alignment = FlowContainer.ALIGNMENT_END
	controls.add_child(actions)
	place(actions,440,545 if g.claims.size() > 5 else 653,924,105)
	var own: bool = g.actor == g.seat
	if own and g.phase == Round.Phase.DISCARD and Cards.ITEMS.has(int(g.card)):
		item_bar = ItemBar.new()
		item_bar.configure(int(g.card), int(g.get("item_wait", 0)))
		item_bar.used.connect(func(source, target): send("item", source, target))
		controls.add_child(item_bar)
		place(item_bar, 790, 851, 585, 42)
	if own and not g.get("preview", []).is_empty():
		var stars := Stargaze.new()
		stars.tiles = g.preview
		stars.wildcard = g.wildcard
		stars.confirmed.connect(func(indices): send("stargaze",-1,-1,indices))
		controls.add_child(stars)
	if own and not g.get("pair", []).is_empty():
		var submit := button(actions,"打出两张（%d/2）" % selected.size(),send.bind("discard_pair",-1,-1,selected.map(func(i): return int(g.hand[i]))))
		submit.disabled = selected.size() != 2
	var separate_single: bool = g.drawn != g.wildcard or g.card == Cards.Id.HEROIC
	var right := Layout.right_draws(g.hand, g.drawn, g.get("pair", []), g.get("supplement_for_pair", false), separate_single)
	var order := Layout.hand_order(g.hand, g.wildcard, right)
	var locks: Array = g.locks.duplicate()
	for i in range(order.size()):
		var idx: int = order[i]
		var face: int = g.hand[idx]
		var locked := locks.has(face)
		locks.erase(face)
		var enabled: bool = bench_slot>=0 or (own and (g.phase in [Round.Phase.REFORGE,Round.Phase.CONVERT] or pool_slot>=0 or (g.phase==Round.Phase.DISCARD and (not locked or g.meld_discard))))
		tile_button(idx,face,Layout.hand_slot(i,order.size(),right.size()),hand_click.bind(idx,locked),enabled,locked)
	if g.card == Cards.Id.PANDORA and g.phase in [Round.Phase.DISCARD,Round.Phase.CLAIM]:
		for i in range(2):
			var caption := "空" if g.bench[i]<0 else Tiles.title(g.bench[i])
			var b := button(controls,"备战席 %d · %s" % [i+1,caption],bench_click.bind(i))
			place(b,55+i*181,703,174,42)
	if g.win: button(actions,"自摸胡牌",choose_win.bind(-1))
	for i in range(g.kongs.size()):
		var kong: Dictionary = g.kongs[i]
		button(actions,ACTIONS[kong.kind]+Tiles.title(kong.tile),send.bind("kong",i))
	for i in range(g.claims.size()):
		var claim: Dictionary = g.claims[i]
		var caption: String = ACTIONS[claim.kind]
		if claim.kind == "chow": caption += " "+Tiles.title(claim.first)+"起"
		if claim.has("tile"): caption += " "+Tiles.title(claim.tile)
		button(actions,caption,choose_win.bind(i) if claim.kind=="win" else send.bind("claim",i))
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
			tile_button(-1,g.pool[i],rect,pool_click.bind(i),true)
		button(actions,"完成交换",send.bind("finish_exchange")).disabled = g.needs_draw

func bench_click(i: int) -> void:
	if g.bench[i]>=0:
		send("bench",i,-1)
	else:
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
	elif g.phase==Round.Phase.EXCHANGE: send("swap",pool_slot,idx)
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

func score_controls() -> void:
	var final_hand: bool = g.stage=="finished"
	place(label(controls,"三局总决算" if final_hand else "第 %d 局结算" % g.number,40),95,120,820,66)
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
		place(label(controls,"第 %d 局　%s%s　　%s" % [i+1,who,row.result,"  /  ".join(deltas)],22),100,396+58*i,1240,46)
	var last: Dictionary = g.history.back()
	var details := []
	for k in last.details: details.append("%s %d番" % [k,last.details[k]])
	var summary := label(controls,str(last.payment)+"　"+" · ".join(details),18,Art.DIM)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	place(summary,100,568,1230,80)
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
