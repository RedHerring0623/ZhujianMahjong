extends "res://ui/menu_style.gd"

signal play(action: Dictionary)
signal leave
signal rematch
const FanBook = preload("res://ui/fan_book.gd")
var book: FanBook
var local_fans := []
const ListenPicker = preload("res://ui/listen_picker.gd")
var pointer_on_table := Vector2(-1,-1)
const ItemBar = preload("res://ui/item_bar.gd")
const Decision = preload("res://ui/augment_decision.gd")
var item_bar: ItemBar
var selected_item := -1
const Round = preload("res://game/round.gd")
const Cards = preload("res://game/augments.gd")
const Tiles = preload("res://game/tiles.gd")
const Layout = preload("res://ui/table_layout.gd")
const HandTile = preload("res://ui/hand_tile.gd")
const Picker = preload("res://ui/win_picker.gd")
const Stargaze = preload("res://ui/stargaze.gd")
const AugmentBadge = preload("res://ui/augment_badge.gd")
var badges: Array[AugmentBadge] = []
const CardPanel = preload("res://ui/augment_panel.gd")
const Gallery = preload("res://ui/character_gallery.gd")
const SkillBadge = preload("res://ui/technique_badge.gd")
const SkillPicker = preload("res://ui/technique_picker.gd")
var gallery: Gallery
const ACTIONS := {"pass_lock":"过胡锁手","pung":"碰","kong":"明杠","win":"胡","chow":"吃","added":"补杠","concealed":"暗杠"}
const Motion = preload("res://ui/table_playback.gd")
var motion := Motion.new()
var voice := preload("res://ui/table_voice.gd").new()
const Felt = preload("res://ui/table_felt.gd")
var felt := Felt.new()
const Settlement = preload("res://ui/settlement.gd")
const CharacterScore = preload("res://ui/character_score.gd")
var settlement: Settlement
var settled_round := -1
var draft_panel: CardPanel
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
	add_child(voice)
	add_child(motion.marker_layer)
	felt.mount(self)
	for owner in range(4):
		var badge := AugmentBadge.new()
		badge.font = font
		if Phone.active:
			badge.gui_input.connect(func(event):
				if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
					badge.inspect_cards(self))
		add_child(badge)
		badges.append(badge)
	controls.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(controls)
	controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(motion)
	motion.font = font
	update_room(room)

func update_room(value: Dictionary) -> void:
	if not g.is_empty() and room.rev == value.rev:
		if room.get("members", []) != value.get("members", []):
			queue_redraw()
		room = value
		if g.stage=="finished":
			_update_rematch()
		return
	var first := g.is_empty()
	var same_decision: bool = not first and room.game.has("input_rev") and room.game.input_rev == value.game.get("input_rev")
	var previous_rev := int(room.rev)
	var bench_changed: bool = room.game.get("bench",[]) != value.game.get("bench",[])
	var previous: Dictionary = room.game
	room = value
	voice.update({} if first else previous,room.game)
	if room.game.stage=="characters" and is_instance_valid(gallery) and gallery.is_inside_tree():
		g = room.game
		gallery.sync(g)
		return
	if is_instance_valid(draft_panel) and draft_panel.is_inside_tree() and room.game.stage == "draft" and draft_panel.hand_number == int(room.game.number) and draft_panel.update_offers(room.game.offers,room.game.get("rerolls",[])):
		g = room.game
		draft_panel.extra_slots = Array(PackedInt32Array(g.get("extra_slots",[])))
		draft_panel.update_ready(int(g.ready))
		draft_panel._update_inputs()
		return
	if is_instance_valid(settlement) and (room.game.stage == "draft" or settled_round != int(room.game.number)):
		_close_settlement()
	if room.game.stage in ["characters","draft"] or (not first and g.number != room.game.number):
		motion.reset()
	var was_busy := not motion.actions_ready()
	if not first:
		for event in room.game.get("events", []):
			if int(event.rev) > previous_rev and event.board.number == room.game.number:
				_enqueue_event(event,previous)
				previous = event.board
	if was_busy:
		if bench_changed:
			refresh()
		return
	if motion.actions_ready() and same_decision and room.game.stage=="between" and room.game.has("trade") and g.get("trade",{})==room.game.trade:
		g = room.game
		return
	if motion.actions_ready() and same_decision and room.game.stage == "play":
		g = room.game
		motion.present(g)
		voice.ready_to_act(g)
		_update_badges()
		return
	_reset_controls()

func _reset_controls() -> void:
	selected.clear()
	pool_slot = -1
	bench_slot = -1
	picking_win = false
	refresh()

func _open_fans() -> void:
	if is_instance_valid(book):
		return
	book = FanBook.new()
	book.track(local_fans,room.game.get("history",[]),int(room.game.seat),room.get("local",false))
	book.return_text = "返回牌桌"
	if g.stage=="characters":
		book.return_text = "返回选角"
	elif g.stage=="draft":
		book.return_text = "返回选卡"
	elif g.has("trade") and not is_instance_valid(settlement):
		book.return_text = "返回换卡"
	elif g.stage!="play":
		book.return_text = "返回结算"
	if is_instance_valid(settlement):
		settlement.hide()
	book.closed.connect(func():
		book = null
		if is_instance_valid(settlement):
			settlement.show())
	# The leave / end-match controls are siblings of this board.
	var host := get_parent() if get_parent() is Control else self
	host.add_child(book)

func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and not event.echo and event.keycode==KEY_F1 and not has_node("PhoneDialog"):
		get_viewport().set_input_as_handled()
		_open_fans()

func cancel_action() -> bool:
	if is_instance_valid(book):
		book._close()
		return true
	if Phone.close_dialog(self):
		return true
	if controls.has_node("TechniquePicker"):
		controls.get_node("TechniquePicker").close()
		return true
	if controls.has_node("AugmentDecision"):
		return controls.get_node("AugmentDecision").cancel()
	for child in controls.get_children():
		if child is ListenPicker:
			child._close()
			return true
		if child is HandTile and child.armed:
			child.armed = false
			_update_hover()
			return true
	if picking_win or bench_slot>=0 or pool_slot>=0 or not selected.is_empty() or (is_instance_valid(item_bar) and item_bar.active):
		_reset_controls()
		return true
	return false

func _process(delta: float) -> void:
	if is_instance_valid(settlement):
		settlement.advance(delta)
	if get_viewport().gui_is_dragging():
		return
	if not motion.actions_ready() and motion.elapsed==0 and delta>0:
		var step: Dictionary = motion.queue[0]
		var audible: bool = is_visible_in_tree() and not step.get("quiet",false) and delta < float(step.duration)+float(step.get("hold",0.0))
		# Multiple public techniques may resolve on the same winning discard.
		var last_action := true
		for i in range(1,motion.queue.size()):
			if motion.queue[i].kind!=Motion.Kind.TECHNIQUE:
				last_action = false
				break
		var won: bool = last_action and room.game.has("settlement") and int(room.game.history.back().winner)>=0
		var waiting: bool = last_action and int(room.game.get("phase",-1))==Round.Phase.CLAIM
		voice.step(step,audible,won,waiting)
		if audible and not won: motion.pace_voice(voice.remaining_seconds())
	if motion.advance(delta):
		_reset_controls()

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
		board.drawn != board.wildcard or Cards.find(_cards(board),"double_draw") != 0)

func _hand_order(board: Dictionary) -> Array:
	var order := Layout.hand_order(board.hand, board.wildcard, _right(board))
	for tile in _reserved_in_hand(board):
		for i in range(order.size()):
			if board.hand[order[i]] == tile:
				order.remove_at(i)
				break
	return order

func _flags(values: Array, locked: Array) -> PackedByteArray:
	var locks := locked.duplicate()
	var flags := PackedByteArray()
	for face in values:
		flags.append(int(locks.has(face)))
		locks.erase(face)
	return flags

func _enqueue_event(event: Dictionary, previous: Dictionary) -> void:
	var frame: Dictionary = event.board
	var owner := int(event.owner)
	var seat := posmod(owner - int(frame.seat),4)
	match event.kind:
		"deal":
			var revealed := {}
			for i in range(4):
				if not frame.revealed[i].is_empty():
					revealed[posmod(i-int(frame.seat),4)] = frame.revealed[i]
			motion.deal(frame.hand, posmod(int(frame.dealer)-int(frame.seat),4), _flags(frame.hand,frame.locks), revealed, int(frame.wildcard))
		"draw":
			var right := _right(frame)
			var values: Array = frame.revealed[owner].duplicate()
			if seat == 0:
				values = _hand_order(frame).map(func(i): return frame.hand[i])
			var count := values.size() if seat == 0 else int(frame.counts[owner])
			var locks := _flags(values,frame.locks) if seat == 0 else PackedByteArray()
			motion.pickup(seat,values,count,event.get("tiles",[]),int(event.count),right.size(),locks)
		"discard":
			var count: int = frame.rivers[owner].size()
			var throws := []
			var used := []
			for tile in event.tiles:
				var old_count: int = int(frame.counts[owner]) + event.tiles.size()
				var source := Layout.back_slot(seat,old_count-1,old_count)
				var visible: bool = seat == 0 or not frame.revealed[owner].is_empty()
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
			var groups: Array = frame.melds[owner]
			var meld: Dictionary = groups[int(event.index)]
			motion.show_meld(seat,event.index,_nickname(owner)+" · "+ACTIONS[meld.kind],meld,Layout.meld_slot(seat,groups,event.index))
		"augment":
			var caption := str(event.caption) if seat == 0 else _nickname(owner)+" · "+str(event.caption)
			motion.show_augment(int(event.id),caption,event.before if seat == 0 else [],event.after if seat == 0 else [])
		"technique":
			var id := int(frame.characters[owner]) if frame.has("characters") else 0
			var skill: String = frame.techniques[owner].kind
			var public_faces: Array = event.get("faces",frame.techniques[owner].faces)
			# A single action can emit a discard or chow and then its skill.
			# Only the skill should speak, at the start of its own visible step.
			var response := skill=="predict_suit" and event.has("faces")
			var weight := 2*int(frame.techniques[owner].has("earned"))+int(seat==0)
			var quiet := false
			for i in range(motion.queue.size()-1,-1,-1):
				var prior: Dictionary = motion.queue[i]
				if prior.kind==Motion.Kind.TECHNIQUE:
					# Duplicate characters can predict the same throw. Show all
					# results, but speak just one hit (prefer the viewer on ties).
					if response and prior.has("response_weight") and not prior.get("quiet",false):
						if prior.response_weight<weight: prior.quiet = true
						else: quiet = true
					continue
				var rewarded_chow: bool = prior.kind==Motion.Kind.MELD and prior.meld_kind=="chow" and skill=="show_chow" and event.has("faces")
				if prior.owner==owner and (prior.kind==Motion.Kind.DISCARD or rewarded_chow):
					prior.with_technique = true
				elif prior.kind==Motion.Kind.DISCARD and response:
					prior.skip_report = true
				break
			motion.show_technique(id,skill,event.caption,event.before if seat==0 else [],event.after if seat==0 else [],public_faces)
			motion.queue.back().resolved = event.has("faces")
			if response:
				motion.queue.back().response_weight = weight
				motion.queue.back().quiet = quiet
		_: return
	motion.attach_frame(frame,bool(room.members[owner].get("is_bot",false)))
	motion.queue.back().owner = owner

func send(op: String, value := -1, extra := -1, tiles := []) -> void:
	play.emit({"op":op,"value":value,"extra":extra,"tiles":tiles})

func refresh() -> void:
	if is_instance_valid(book):
		book.layout_phone()
	Phone.close_dialog(self)
	item_bar = null
	for n in controls.get_children():
		controls.remove_child(n)
		n.queue_free()
	motion.present(room.game)
	g = motion.shown
	_update_badges()
	felt.update_scene(g.stage=="play",not picking_win and (not Phone.active or g.get("claims",[]).is_empty()))
	queue_redraw()
	match g.stage:
		"characters":
			var previous := gallery.selected if is_instance_valid(gallery) else Round.Characters.FIRST_PICK
			gallery = Gallery.new()
			# Older referees only accept the initial four IDs.
			gallery.available = Array(PackedInt32Array(g.get("character_ids",[1,2,3,4]))).filter(func(id):return Round.Characters.ROSTER.has(id))
			gallery.selected = previous if previous in gallery.available else gallery.available.front()
			gallery.preview.connect(voice.preview)
			gallery.chosen.connect(func(id): send("character",id))
			controls.add_child(gallery)
			gallery.sync(g)
		"draft": draft_controls()
		"play":
			if motion.actions_ready():
				voice.ready_to_act(g)
			table_controls()
			if Phone.active:
				felt.weather.reserve_edges(Cards.find(_cards(g),"bench")!=0,item_bar!=null)
		_: score_controls()
	_update_hover()

func _input(event: InputEvent) -> void:
	if not Phone.active and event is InputEventMouse:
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
				if not Phone.active:
					face = child.face_at(pointer_on_table)
				break
			if child is HandTile and child.visible and child.has_meta("hand_tile") and (child.armed if Phone.active else child.get_rect().has_point(pointer_on_table)):
				face = child.tile
				break
	if face != motion.hovered_face:
		motion.hovered_face = face
		motion.queue_redraw()
		queue_redraw()

# Replay frames may omit difficulty. Use the match roster without changing
# server identities or applying the local preference to an online table.
func _nickname(owner: int) -> String:
	var member: Dictionary = room.members[owner]
	if not member.get("is_bot",false):
		return member.name
	var levels: Array = room.game.get("bot_levels",[])
	var level := int(levels[owner]) if owner<levels.size() else int(room.get("bot_level",0))
	return Round.bot_name(member.name,level)

func _seat_title(owner: int) -> String:
	var wind: String = Tiles.WINDS[posmod(owner-int(g.dealer),4)]
	var nickname := _nickname(owner)
	if room.members[owner].get("is_bot",false):
		return "%s %s  %d分 %d花" % [wind,nickname,g.scores[owner],g.flowers[owner].size()]
	if room.members[owner].get("delegated",false):
		nickname = "托管·"+nickname
	elif not room.members[owner].get("online",true):
		nickname = "离线·"+nickname
	if Phone.active:
		var available := 125 if owner == int(g.seat) else 105
		if font.get_string_size(nickname,HORIZONTAL_ALIGNMENT_LEFT,-1,24).x > available:
			while nickname.length()>1 and font.get_string_size(nickname+"…",HORIZONTAL_ALIGNMENT_LEFT,-1,24).x > available:
				nickname = nickname.left(-1)
			nickname += "…"
		return "%s %s · %d分 %d花" % [wind,nickname,g.scores[owner],g.flowers[owner].size()]
	if owner != int(g.seat) and nickname.length() > 6:
		nickname = nickname.left(5)+"…"
	return "%s  %s  %d 分 · %d 花" % [wind,nickname,g.scores[owner],g.flowers[owner].size()]

func _update_badges() -> void:
	var pools: Array = g.get("seat_cards",[])
	if pools.is_empty() and g.number == room.game.number:
		pools = room.game.get("seat_cards",[])
	for owner in range(badges.size()):
		var badge := badges[owner]
		var own := owner == int(g.seat)
		badge.visible = g.stage == "play" and not picking_win
		if not badge.visible:
			continue
		badge.accessibility_name = "%s的海克斯" % _nickname(owner)
		if not Phone.active:
			badge.tooltip_text = badge.accessibility_name
		badge.cards_available = own or owner < pools.size()
		badge.cards = _cards(g) if own else PackedInt32Array(pools[owner] if badge.cards_available else [])
		badge.progress.clear()
		if own:
			if Phone.active:
				place(badge,1167+Phone.extra,7,77,77)
			else:
				place(badge,620,20,52,52)
			var progress: Dictionary = g.progress if g.has("progress") else Round.Effects.progress_for(badge.cards,g)
			for id in progress:
				badge.progress[int(id)] = progress[id]
		elif Phone.active:
			var x: float = [0,1335+Phone.extra,364,33-Phone.extra][_relative(owner)]
			place(badge,x,101 if _relative(owner)==2 else 279,72,72)
		else:
			var pos := Layout.seat_pos(_relative(owner))
			var width := Felt.player_width(font,_seat_title(owner))
			place(badge,pos.x-width/2-37,pos.y-16,32,32)

func _draw() -> void:
	if g.is_empty() or g.stage=="characters": return
	if not Phone.active or not _own_skill():
		Felt.masthead(self,heading)
	var room_name := "人机海克斯" if room.get("local",false) else "房间 %s" % room.code
	if room.has("modset"):
		room_name = "扩展房 %s" % room.code
	var title_text := "%s  ·  第 %d / %d 局" % [room_name,g.number,g.get("total_hands",3)]
	if Phone.active:
		Felt.phone_header(self,font,title_text,g.wildcard if g.stage=="play" else -1,g.get("scoring_joker",0)<0)
	else:
		Art.label(self,font,Vector2(288,51),title_text,20,Art.DIM)
	if g.stage != "play": return
	if not Phone.active:
		Art.face(self,Rect2(1132,17,32,43),g.wildcard)
		Art.label(self,font,Vector2(1179,51),("封印 · " if g.get("scoring_joker",g.wildcard)<0 else "癞子 · ")+Tiles.title(g.wildcard),20,Art.IVORY)
	if not (motion.actions_ready() and g.actor == g.seat and g.phase == Round.Phase.EXCHANGE):
		felt.compass(self,font,g.wall,_relative(g.dealer),motion.active_seat())
	for abs_seat in range(4):
		var rel := posmod(abs_seat-int(g.seat),4)
		var title := _seat_title(abs_seat)
		if rel != 0:
			var pos := Layout.seat_pos(rel)
			Felt.opponent(self,font,pos,title,motion.active_seat()==rel)
		elif Phone.active:
			Art.label(self,font,Vector2(38-Phone.extra,687),title,24,Art.GOLD,316)
		else:
			Art.label(self,font,Vector2(55,710),title,20,Art.IVORY)
	motion.paint_tiles(self)
	Felt.prompts(self,font,g.last,hint(),has_action())

func has_action() -> bool:
	# Intermediate replay frames have no claim options until input is enabled.
	return motion.actions_ready() and (g.actor == g.seat or not g.claims.is_empty())

func hint() -> String:
	if not motion.actions_ready():
		return motion.caption()
	if bench_slot >= 0: return "选择放入备战席的手牌"
	if not g.claims.is_empty(): return "请选择应牌方式"
	if g.get("withdraw",false): return "已听牌 · 可撤听或继续"
	if g.get("pass_locked",false): return "已锁手 · 仅可自摸"
	if g.get("listening",false): return "已听牌 · 可自摸或跳过" if g.get("win",false) else "已听牌 · 等待胡牌"
	if g.phase == Round.Phase.CLAIM: return "等待其他玩家应牌"
	if g.actor != g.seat: return "等待 "+_nickname(int(g.actor))+" 操作"
	if g.get("technique",{}).get("kind")=="river_complement" and motion.hovered_face>=0:
		var targets := Round.Technique.river_targets(g.rivers,int(g.seat),motion.hovered_face,int(g.wildcard))
		if not targets.is_empty(): return "若留在河尾，下巡可织"+SkillPicker.names(targets)
	if g.has("claim_notice") or g.has("risk"): return Decision.discard_hint(g)
	match int(g.phase):
		Round.Phase.SUIT: return "请选择季节" if not g.get("suits",[]).is_empty() and g.suits[0]>=34 else "请选择起手花色"
		Round.Phase.PLEDGE: return "请决定本局是否立约"
		Round.Phase.PREPARE: return "请选择碰后调整或跳过" if g.get("meld_discard",false) else "请选择起手调整或跳过"
		Round.Phase.SUPPLEMENT: return "请选择杠后补牌"
		Round.Phase.REFORGE: return "点选最多 %d 张手牌，再确认变形"%g.get("reforge_limit",7)
		Round.Phase.CONVERT: return "点击手牌或备战席的牌变为癞子" if Cards.find(_cards(g),"bench") != 0 else "选择一张手牌变为癞子"
		Round.Phase.EXCHANGE: return "选择一张摸牌" if g.needs_draw else ("点击要换出的手牌" if pool_slot>=0 else ("先选换牌区，再选手牌" if Phone.active else "拖动手牌与换牌区的牌交换，或点击选牌"))
		Round.Phase.STARGAZE: return Stargaze.hint(Cards.find(_cards(g),"reorder"))
	if not g.get("pair", []).is_empty():
		return "点选两张手牌，一起打出" if g.get("supplement_for_pair", false) else "摸入%s、%s · 选两张打出" % [Tiles.title(g.pair[0]), Tiles.title(g.pair[1])]
	return "点选手牌，再点同一张打出" if Phone.active else "轮到你出牌"

# A fresh state poll after a move is authoritative, including when a request failed.
func retry_unconfirmed_pick() -> void:
	if is_instance_valid(gallery) and gallery.is_inside_tree() and gallery.pending:
		gallery.sync(room.game,true)
	if is_instance_valid(draft_panel) and draft_panel.is_inside_tree():
		if draft_panel.submitted:
			refresh()
		else:
			draft_panel.retry_reroll()

func draft_controls() -> void:
	var panel := CardPanel.new()
	draft_panel = panel
	panel.online = true
	panel.local_draft = room.get("local",false)
	panel.offers = g.offers.duplicate()
	panel.rerolls = g.get("rerolls",[]).duplicate()
	panel.extra_slots = Array(PackedInt32Array(g.get("extra_slots",[])))
	panel.ready_count = g.ready
	panel.hand_number = g.number
	if g.has("characters"):
		panel.characters = Array(PackedInt32Array(g.characters))
		panel.player_seat = int(g.seat)
		panel.players = range(4).map(_nickname)
	for card in g.get("cards",[]):
		panel.owned_titles.append(Cards.CARDS[int(card)].title)
	panel.font = font
	panel.chosen.connect(func(id): send("pick",id))
	panel.guide_requested.connect(_open_fans)
	panel.reroll_requested.connect(func(slot): send("reroll",slot))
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
	b.accessibility_name = Tiles.title(tile)
	if not Phone.active:
		b.tooltip_text = b.accessibility_name
	if enabled and callback.is_valid():
		b.pressed.connect(callback)
	controls.add_child(b)
	return b

func toggle(index: int, limit: int) -> void:
	if selected.has(index): selected.erase(index)
	elif selected.size()<limit: selected.append(index)
	refresh()

func _claim_button(actions: Control, caption: String, choice: Dictionary, callback: Callable) -> void:
	# On a double discard the preview already shows the whole chow. Keep
	# the claimed tile in the text so even two equal runs are distinct.
	var text := caption
	if Phone.active and choice.has("tile") and choice.kind in ["win","chow","pung","kong"]:
		text = ACTIONS[choice.kind]+Tiles.title(int(choice.tile))
	var b := button(actions,text,callback)
	b.accessibility_name = caption
	if choice.kind == "win":
		Ink.primary_button(b)
	var faces := Art.claim_tiles(choice,g.offered)
	if Phone.active:
		Art.phone_action(b,font,faces)
		return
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
	item_bar.selecting.connect(func():
		for tile in controls.get_children():
			if tile is HandTile and tile.armed:
				tile.armed = false
		_update_hover())
	item_bar.used.connect(func(source,target): play.emit({"op":"item","card":selected_item,"value":source,"extra":target}))
	Decision.connect_item(item_bar,controls,g,play.emit)
	if items.size() > 1 and Phone.active:
		var change := button(item_bar,"切换道具",func():
			selected_item = items[(items.find(selected_item)+1)%items.size()]
			refresh())
		change.add_theme_font_size_override("font_size",23)
		change.custom_minimum_size = Vector2(143,74)
		item_bar.move_child(change,1)
	elif items.size() > 1:
		var selector := OptionButton.new()
		for id in items:
			selector.add_item(Cards.ITEMS[id],id)
		selector.select(items.find(selected_item))
		selector.item_selected.connect(func(i): selected_item = items[i]; refresh())
		item_bar.add_child(selector)
		item_bar.move_child(selector,1)
	controls.add_child(item_bar)
	if not Phone.active:
		place(item_bar,265,854,955,42)

func _guide_button() -> void:
	var guide := button(controls,"番型表",_open_fans)
	if Phone.active:
		place(guide,1028+Phone.extra,9,125,72)
	else:
		place(guide,965 if _own_skill() else 772,17,120,47)

func _own_skill() -> bool:
	return g.has("techniques") and not g.techniques[int(g.seat)].is_empty()

func _skill_buttons() -> void:
	for seat in g.get("techniques",[]).size():
		if g.techniques[seat].is_empty() and not SkillBadge.targeted(g,seat): continue
		var badge := SkillBadge.new()
		badge.setup(g,seat,font,motion.actions_ready(),Cards.find(_cards(g),"bench")!=0)
		badge.pressed.connect(_inspect_skill.bind(seat,badge.hero))
		controls.add_child(badge)

func _inspect_skill(seat: int, id: int) -> void:
	if not motion.actions_ready() or controls.has_node("TechniquePicker"): return
	var reason := "轮到自己出牌时可用"
	if g.get("listening",false): reason="已报听或锁手，无法发动主动技能"
	SkillPicker.open(controls,g.techniques[seat],g.get("technique",{}),id,seat==int(g.seat),play.emit,reason,int(g.seat),range(4).map(_nickname))

func table_controls() -> void:
	_guide_button()
	if not picking_win: _skill_buttons()
	if Cards.find(_cards(g),"bench") != 0:
		_make_bench()
	if not motion.actions_ready():
		if not motion.animates_hand():
			_make_hand(false)
		_make_items(false)
		return
	if not room.game.has("events"):
		place(label(controls,"此服务器未提供回合动画，请更新联机服务端。",17,Art.GOLD),270,710,770,36)
	if picking_win:
		win_picker()
		return
	if g.actor==g.seat and (g.has("suits") or g.has("tail") or g.has("prepare") or g.has("pledge")):
		_make_hand(false)
		Decision.pending(controls,g,play.emit)
		return
	var actions := Art.phone_actions(controls) if Phone.active else HFlowContainer.new()
	if Phone.active and g.claims.size()>=5:
		actions.add_theme_constant_override("h_separation",10)
	if not Phone.active:
		actions.alignment = FlowContainer.ALIGNMENT_END
		controls.add_child(actions)
		var action_y := 682 if g.claims.size() + g.kongs.size() <= 3 else 653
		place(actions,440,545 if g.claims.size() > 5 else action_y,924,105)
	var own: bool = g.actor == g.seat
	if own and not g.get("preview", []).is_empty():
		var stars := Stargaze.new()
		stars.caption = Cards.title_for(_cards(g),"reorder","观星")
		stars.choose_one = Cards.trait_for(Cards.find(_cards(g),"reorder"),"reorder").get("take_first",false)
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
		strip.position = Layout.hand_area().position
		strip.size = Layout.hand_area().size
		_bind_exchange_drag(strip,false,-1)
	_make_hand(true)
	_make_items(own and not g.get("listening",false) and g.phase == Round.Phase.DISCARD)
	if own:
		for entry in Decision.actions(controls,g,play.emit):
			button(actions,entry[0],entry[1])
	if not g.get("listen_discards",[]).is_empty():
		button(actions,"听牌",_open_listen)
	if g.win and g.get("listening",false):
		button(actions,"跳过自摸",send.bind("skip_win"))
	if g.win:
		Ink.primary_button(button(actions,"自摸胡牌",choose_win.bind(-1)))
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
		var bounds := Layout.augment_tray(g.pool.size())
		var panel := Control.new()
		controls.add_child(panel)
		place(panel,bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y)
		panel.draw.connect(func():
			Ink.panel(panel,Rect2(Vector2.ZERO,panel.size),Ink.INK,Ink.GOLD)
			Art.centered(panel,font,Rect2(0,0,panel.size.x,48),"换牌区 · %d 张" % g.pool.size(),26 if Phone.active else 22,Ink.GOLD)
			Ink.rule(panel,Vector2(panel.size.x/2,48),panel.size.x/2-30,Ink.LINE)
		)
		for i in range(g.pool.size()):
			var rect := Layout.augment_slot(i,g.pool.size())
			if i == pool_slot:
				rect.position.y -= 10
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
		var b := tile_button(idx,face,Layout.hand_slot(i,order.size(),right.size()),Callable(),enabled,locked)
		if enabled and (not locked or g.meld_discard):
			b.risk_mark = Decision.risk_mark(g.get("risk",{}),face)
		if enabled:
			b.pressed.connect(hand_click.bind(idx,locked,b))
		b.set_meta("hand_tile",true)
		if interactive and g.actor == g.seat and g.phase == Round.Phase.EXCHANGE:
			_bind_exchange_drag(b,false,idx)
		elif Cards.find(_cards(g),"bench") != 0:
			if interactive and _bench_enabled():
				b.disabled = false
			_bind_bench_drag(b,face,-1)

func _bind_exchange_drag(control: Control, pool: bool, index: int) -> void:
	var start := Callable()
	if index >= 0:
		start = func(_pos):
			HandTile.drag_preview(control,g.pool[index] if pool else g.hand[index],g.wildcard)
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
	return Cards.find(_cards(g),"bench") != 0 and not g.get("listening",false) and not picking_win and motion.kind() == Motion.Kind.IDLE and int(g.phase) in [Round.Phase.DISCARD,Round.Phase.CLAIM]

func _make_bench() -> void:
	if Phone.active:
		place(label(controls,"备战席",22,Art.DIM),54-Phone.extra,103,165,35)
	elif motion.bench_flips.is_empty():
		place(label(controls,"备战席",16,Art.DIM),40,730,134,30)
	var enabled := _bench_enabled()
	var strip := Control.new()
	controls.add_child(strip)
	strip.position = Layout.hand_area().position
	strip.size = Layout.hand_area().size
	_bind_bench_drag(strip,-1,-1)
	var slots := _live_bench(g)
	if slots.is_empty():
		slots = g.get("bench",[-1,-1])
	for i in range(slots.size()):
		var face: int = slots[i]
		var b := button(controls,"选牌" if bench_slot == i else "＋",bench_click.bind(i))
		var bounds := Layout.bench_slot(i)
		b.position = bounds.position
		b.size = bounds.size
		b.disabled = not enabled if face < 0 else not _can_return_bench(i,face)
		if not Phone.active:
			b.tooltip_text = "点击变为癞子，拖回手牌可取回" if _choosing_conversion() and face >= 0 else "手牌拖入或点选放入。点槽或拖回手牌可取回。"
		var shown_face := motion.bench_face(i,face)
		if shown_face >= 0:
			b.text = ""
		if shown_face >= 0 and not motion.bench_flips.has(i):
			b.draw.connect(func():
				var area := Layout.bench_face()
				Art.face(b,area,shown_face)
				if shown_face == g.wildcard:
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
			HandTile.drag_preview(control,face,g.wildcard)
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
		pool_slot = -1 if pool_slot==i else i
		refresh()

func hand_click(idx: int, locked: bool, tile: HandTile = null) -> void:
	var face: int = g.hand[idx]
	if is_instance_valid(item_bar) and item_bar.active:
		item_bar.select_tile(idx,face,g.wildcard,g.rivers[int(g.seat)])
		return
	if bench_slot>=0: send("bench",bench_slot,face)
	elif g.phase==Round.Phase.REFORGE: toggle(idx,int(g.get("reforge_limit",7)))
	elif g.phase == Round.Phase.EXCHANGE:
		if pool_slot >= 0 and not g.needs_draw:
			send("swap",pool_slot,idx)
	elif g.phase==Round.Phase.CONVERT: send("convert",face)
	elif not g.get("pair", []).is_empty(): toggle(idx,2)
	elif tile != null and not tile.confirm_tap(): _update_hover()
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
	var cancel := button(controls,"返回牌桌",func(): picking_win=false; refresh())
	cancel.position = Picker.cancel_rect().position
	cancel.size = Picker.cancel_rect().size
	var confirm := button(controls,"按此牌型胡牌",func(): confirm_win(picker.selected))
	confirm.position = Picker.confirm_rect().position
	confirm.size = Picker.confirm_rect().size
	if Phone.active:
		Ink.primary_button(confirm)
	picker.selection_changed.connect(func(ok): confirm.disabled=not ok)

func _show_settlement() -> void:
	voice.result(g)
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
		# JSON numbers are floats. Both the film and the hand breakdown erase
		# one physical copy of the winning tile by its integer face.
		result.hands[result.winner] = Array(PackedInt32Array(last.hand))
		result.melds[result.winner] = data.melds
		if data.has("rivers"):
			result.rivers = data.rivers
			result.winning_river_index = int(data.get("winning_river_index",-1))
		else:
			# Older servers expose the public river before the winning copy was claimed.
			var events: Array = g.get("events",[])
			if not events.is_empty():
				var frame: Dictionary = events.back().board
				if int(frame.number) == result.number:
					result.rivers = frame.rivers.duplicate(true)
					if result.turn != result.winner and not result.rob_kong and int(frame.last_river_seat) == result.turn:
						var river: Array = result.rivers[result.turn]
						var index := PackedInt32Array(river).rfind(result.winning_tile)
						if index >= 0:
							result.winning_river_index = index
							river.remove_at(index)
	settled_round = g.number
	settlement = Settlement.new()
	settlement.game = result
	settlement.viewer_seat = int(g.seat)
	settlement.seat_titles = range(4).map(_player_title)
	settlement.font = font
	settlement.heading = heading
	settlement.visible = not is_instance_valid(book)
	add_child(settlement)
	var next := button(settlement,"跳过动画",func():
		if settlement.finished():
			_close_settlement()
			refresh()
		else:
			settlement.finish())
	settlement.completed.connect(func(): next.text = "下一步")
	if Phone.active:
		next.position = Settlement.next_button().position
		next.size = Settlement.next_button().size
	else:
		place(next,1020,811,180,48)

func _close_settlement() -> void:
	remove_child(settlement)
	settlement.queue_free()
	settlement = null

func _history_line(index: int) -> String:
	var row: Dictionary = g.history[index]
	var deltas := PackedStringArray()
	for value in row.delta:
		deltas.append("%+d" % value)
	var who := "" if row.winner<0 else _nickname(int(row.winner))+"　"
	return "第 %d 局　%s%s　　%s" % [index+1,who,row.result,"  /  ".join(deltas)]

func _last_payment() -> String:
	var last: Dictionary = g.history.back()
	var details := PackedStringArray()
	for key in last.details:
		details.append("%s %d番" % [key,last.details[key]])
	return str(last.payment)+"　"+" · ".join(details)

func _trade_panel() -> void:
	var trade: Dictionary = g.trade
	var id := int(trade.target)
	var panel := CardPanel.new()
	draft_panel = panel
	panel.font = font
	panel.online = true
	panel.offers = trade.choices.duplicate()
	panel.trade_title = "选择替代卡" if id else "选择换出卡"
	var prefix: String = Cards.CARDS[int(trade.owner)].title
	if id:
		panel.trade_hint = prefix+"　·　选一张同品质卡永久替换「"+Cards.CARDS[id].title+"」及其资源"
	else:
		panel.trade_hint = prefix+"　·　先点选要换出的卡，查看三张候选后仍可保留原卡"
	var op := "replace" if id else "redraft"
	panel.chosen.connect(func(value): send(op,value))
	panel.guide_requested.connect(_open_fans)
	panel.closed.connect(func(): send(op,-1))
	controls.add_child(panel)

func _next_hand() -> Button:
	var text := "继续下一局" if g.carry.is_empty() else ("跳过留牌" if selected.is_empty() else "带入五张")
	var next := button(controls,text,send.bind("next",-1,-1,selected.map(func(i): return int(g.carry[i]))))
	next.disabled = not selected.is_empty() and selected.size()!=5
	return next

func _balance_text(seat: int) -> String:
	if room.has("modset"):
		return "扩展房 · 不计积分"
	var title := "本地积分" if room.get("local",false) else "账户积分"
	return "%s  %d" % [title,room.members[seat].points]

func _leave_button() -> Button:
	return button(controls,"返回房间" if room.get("local",false) else "返回大厅",func(): leave.emit())

func _rematch_button(rect: Rect2) -> void:
	if not room.get("managed",false) or room.get("local",false):
		return
	var again := button(controls,"原桌再来",func(): rematch.emit())
	again.name = "Rematch"
	place(again,rect.position.x,rect.position.y,rect.size.x,rect.size.y)
	Ink.primary_button(again)
	_update_rematch()

func _update_rematch() -> void:
	var again := controls.get_node_or_null("Rematch") as Button
	if not again: return
	var players: Array = room.members.filter(func(p): return not p.is_bot and p.active)
	var confirmed := players.filter(func(p): return p.again)
	again.disabled = confirmed.any(func(p): return p.seat==room.seat)
	if again.disabled:
		again.text = "等待牌友 %d / %d" % [confirmed.size(),players.size()]

func _player_title(index: int) -> String:
	var nickname := _nickname(index)
	if not g.has("characters"): return nickname
	var prefix: String = Round.Characters.ROSTER[int(g.characters[index])].name+" · "
	var title := prefix+nickname
	# The narrowest card has room for 264 px at the phone font size.
	while nickname.length()>1 and font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,28).x>264:
		nickname = nickname.left(nickname.length()-1)
		title = prefix+nickname+"…"
	return title

func score_controls() -> void:
	if g.has("settlement") and settled_round != int(g.number):
		_show_settlement()
	if is_instance_valid(settlement):
		return
	if g.has("trade") and not g.get("confirmed",false):
		_trade_panel()
		return
	_guide_button()
	var final_hand: bool = g.stage=="finished"
	if final_hand:
		voice.final_scores(g)
	var title := "%d 局总决算" % g.get("total_hands",3) if final_hand else "第 %d 局结算" % g.number
	var pool_titles := PackedStringArray()
	for card in g.get("cards",[]):
		pool_titles.append(Cards.CARDS[int(card)].title)
	if Phone.active or g.has("characters"):
		_column_score(title,final_hand,pool_titles)
		return
	place(label(controls,title,40),95,120,820,66)
	place(label(controls,"已选海克斯　" + " · ".join(pool_titles),18,Art.GOLD),100,178,1230,32)
	for i in range(4):
		var x := 100+326*i
		place(label(controls,_player_title(i),25),x,210,294,45)
		place(label(controls,"%+d 分" % g.scores[i],36,Art.GOLD),x,267,294,55)
		if final_hand and not room.members[i].get("is_bot", false):
			place(label(controls,_balance_text(i),19,Art.DIM),x,329,294,36)
	for i in range(g.history.size()):
		place(label(controls,_history_line(i),22),100,370+41*i,1240,40)
	var summary := label(controls,_last_payment(),18,Art.DIM)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	place(summary,100,580,1230,69)
	if final_hand:
		place(_leave_button(),1040,735,275,56)
		_rematch_button(Rect2(739,735,277,56))
	elif g.confirmed:
		place(label(controls,"等待其他玩家继续  %d / 4" % g.ready),90,732,640,55)
	else:
		if not g.carry.is_empty():
			place(label(controls,Cards.title_for(_cards(g),"carry","留牌")+" · 选五张带入下局，或直接跳过",20),100,654,890,44)
			for i in range(g.carry.size()):
				tile_button(i,g.carry[i],Rect2(95+i*62,724,56,78),toggle.bind(i,5),true)
		place(_next_hand(),1040,655,275,55)

func _column_score(title: String, final_hand: bool, pool_titles: PackedStringArray) -> void:
	var safe := Phone.bounds().grow(-65)
	var x := safe.position.x
	var width := safe.size.x
	place(label(controls,title,43),x,108,355,61)
	var pool := label(controls,"已选海克斯　"+" · ".join(pool_titles),25 if Phone.active else 22,Art.GOLD)
	pool.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	place(pool,x+397,116,width-397,49)
	var column := (width+18)/4
	var top := 368 if final_hand else 323
	var portraits := g.has("characters")
	for i in range(4):
		if portraits:
			var score := CharacterScore.new()
			var balance := _balance_text(i) if final_hand and not room.members[i].get("is_bot",false) else ""
			score.setup(g,i,_player_title(i),balance,font,heading)
			controls.add_child(score)
			place(score,x+column*i,203,column-18,292 if final_hand else 257)
			top = int(score.get_rect().end.y)+12
			continue
		var panel := Control.new()
		controls.add_child(panel)
		place(panel,x+column*i,181,column-18,165 if final_hand else 123)
		panel.draw.connect(func(): Ink.panel(panel,Rect2(Vector2.ZERO,panel.size),Ink.INK,Ink.LINE))
		var nickname := label(panel,_player_title(i),26)
		nickname.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		place(nickname,26,10,column-64,41)
		place(label(panel,"%+d 分" % g.scores[i],36,Art.GOLD),26,51,column-64,57)
		if final_hand and not room.members[i].get("is_bot",false):
			place(label(panel,_balance_text(i),24,Art.DIM),26,110,column-64,40)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	controls.add_child(scroll)
	var next_y := 636
	if portraits and not final_hand and g.carry.is_empty():
		next_y = 735
	var bottom := (745 if portraits else 728) if final_hand else next_y-13
	place(scroll,x,top,width,bottom-top)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation",3 if portraits and Phone.active else 8)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	for i in range(g.history.size()+1):
		var summary: bool = i==g.history.size()
		var line := label(rows,_last_payment() if summary else _history_line(i),26 if Phone.active else 21,Art.DIM if summary else Art.IVORY)
		# Ellipsis plus autowrap has a minimum height of one pixel in a VBox.
		line.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if portraits and g.history.size()>1:
		# Keep the last hand and its payment readable below the taller portraits.
		scroll.ensure_control_visible.call_deferred(rows.get_child(-1))
	if final_hand:
		var leave_button := _leave_button()
		place(leave_button,safe.end.x-267,759,267,84)
		if not room.get("managed",false): Ink.primary_button(leave_button)
		_rematch_button(Rect2(safe.end.x-592,759,302,84))
	elif g.confirmed:
		place(label(controls,"等待其他玩家继续  %d / 4" % g.ready,30),x,next_y+28,width,64)
	else:
		if not g.carry.is_empty():
			place(label(controls,Cards.title_for(_cards(g),"carry","留牌")+" · 选五张带入下局，或直接跳过　%d / 5" % selected.size(),26),x,642,width-304,68)
			for i in range(g.carry.size()):
				tile_button(i,g.carry[i],Layout.hand_slot(i,g.carry.size()),toggle.bind(i,5),true)
		var next := _next_hand()
		place(next,safe.end.x-267,next_y,267,78)
		Ink.primary_button(next)
