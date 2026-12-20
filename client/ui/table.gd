extends Control

const Ink = preload("res://ui/ink.gd")
const Felt = preload("res://ui/table_felt.gd")
const Phone = preload("res://ui/phone.gd")
const ListenPicker = preload("res://ui/listen_picker.gd")
var waiting_self_win := false
const ItemBar = preload("res://ui/item_bar.gd")
const Decision = preload("res://ui/augment_decision.gd")
const SkillPicker = preload("res://ui/technique_picker.gd")
var decisions := {}
var item_bar: ItemBar
const Round = preload("res://game/round.gd")
const Store = preload("res://game/local_store.gd")
const Tiles = preload("res://game/tiles.gd")
const Art = preload("res://ui/art.gd")
const HandTile = preload("res://ui/hand_tile.gd")
const Motion = preload("res://ui/table_playback.gd")
const WinPicker = preload("res://ui/win_picker.gd")
const Stargaze = preload("res://ui/stargaze.gd")
const Settlement = preload("res://ui/settlement.gd")
const Layout = preload("res://ui/table_layout.gd")
const FanBook = preload("res://ui/fan_book.gd")
const Augments = preload("res://game/augments.gd")
const AugmentPanel = preload("res://ui/augment_panel.gd")
const AugmentTray = preload("res://ui/augment_tray.gd")
const SEATS := ["我", "右家", "对家", "左家"]
const ACTIONS := {"pass_lock":"过胡锁手", "win":"胡牌", "pung":"碰", "kong":"明杠", "chow":"吃", "concealed":"暗杠", "added":"补杠"}
const CREAM := Color("#f0ebd9")

var game := Round.new()
var store := Store.new()
var hand_id := ""
var receipt := {}
var font := SystemFont.new()
var heading := SystemFont.new()
var controls := Control.new()
var motion := Motion.new()
var voice := preload("res://ui/table_voice.gd").new()
var felt := Felt.new()
var rules_open := false
var book: FanBook
var fans_open: bool:
	get: return is_instance_valid(book) and book.is_inside_tree()
var local_claims := []
var win_options := []
var win_claim := {"kind":"win"}
var pair_selection := []
var pair_submit: Button
var hovered_face := -1
var pointer_on_table := Vector2(-1, -1)
var settlement: Settlement
var normal_game: Round
var choosing_augment := false
var bench_target := -1
var tray := AugmentTray.new()

func _ready() -> void:
	Augments.load_mods()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "PingFang SC", "Noto Sans CJK SC"])
	heading.font_names = PackedStringArray(Ink.BRUSH_FONTS)
	felt.mount(self)
	add_child(motion.marker_layer)
	add_child(controls)
	controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	controls.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(motion)
	add_child(voice)
	voice.configure_local(store.preferred_character(),store.enabled(Store.VOICES))
	motion.font = font
	tray.changed.connect(_on_tray_changed)
	_connect_round(game)
	# Only the standard round has this connection. A trial runs on its own Round.
	game.hand_finished.connect(_settle_standard)
	game.bot_levels.fill(store.bot_level())
	game.rng.randomize()
	Phone.mount(self,_layout_phone,_back)
	_new_hand()
	if get_tree().get_meta("open_hex_test", false):
		get_tree().remove_meta("open_hex_test")
		_show_tests()

func _layout_phone() -> void:
	if fans_open:
		book.layout_phone()
	if not motion.shown.is_empty():
		_refresh()

func _back() -> void:
	if controls.has_node("TechniquePicker"):
		controls.get_node("TechniquePicker").close()
		return
	if fans_open:
		book._close(rules_open)
		return
	if controls.has_node("AugmentDecision") and controls.get_node("AugmentDecision").cancel():
		return
	if rules_open:
		_toggle_rules()
	elif choosing_augment:
		choosing_augment = false
		_refresh()
	elif not win_options.is_empty():
		_cancel_win()
	elif bench_target >= 0 or tray.pool_slot >= 0 or not pair_selection.is_empty() or (is_instance_valid(item_bar) and item_bar.active):
		bench_target = -1
		tray.pool_slot = -1
		pair_selection.clear()
		_refresh()
	else:
		for child in controls.get_children():
			if child is ListenPicker:
				child._close()
				return
			if child is HandTile and child.armed:
				child.armed = false
				_set_hover(-1)
				return
		_leave_table()

func _unsaved() -> bool:
	return normal_game == null and game.phase == Round.Phase.FINISHED and receipt.is_empty()

func _leave_table() -> void:
	if _unsaved():
		Phone.dialog(self,"本局积分尚未保存","离开后将无法补记本局积分。",[
			["重试保存",_retry_save],["放弃并离开",_menu]],"返回牌桌")
	elif not Phone.active or (normal_game == null and game.phase == Round.Phase.FINISHED):
		_menu()
	else:
		Phone.dialog(self,"返回主菜单","未完成的牌局不会计分，离开后将丢失进度。",[["离开牌桌",_menu]],"继续对局")

func _menu() -> void:
	get_tree().change_scene_to_file("res://menu.tscn")

func _settle_standard() -> void:
	receipt = store.settle_standard(hand_id,Store.hand_record(game))

func _account_text() -> String:
	if normal_game != null:
		return "测试模式 · 本局不计入本地积分"
	if receipt.is_empty():
		return store.error
	return "%s　·　本地积分　%d → %d　（%+d）" % [Store.PLAYER,receipt.balance-receipt.net,receipt.balance,receipt.net]

func _retry_save() -> void:
	_settle_standard()
	if is_instance_valid(settlement):
		settlement.account_text = _account_text()
		settlement.queue_redraw()
	_refresh()

func _connect_round(round_state: Round) -> void:
	round_state.opening_dealt.connect(_on_deal)
	round_state.tiles_drawn.connect(_on_draw)
	round_state.meld_formed.connect(_on_meld)
	round_state.augment_triggered.connect(_on_augment)
	round_state.technique_used.connect(_on_technique)
	round_state.technique_resolved.connect(_on_resolution)

func _on_resolution(seat: int, caption: String, faces: Array) -> void:
	motion.show_technique(0,game.technique_for(seat).kind,caption,[],[],faces)
	_capture_frame()

func _on_technique(seat: int, caption: String, before: Array, after: Array) -> void:
	var status := Round.Technique.status(game,seat,0)
	motion.show_technique(0,status.kind,caption,before if seat==0 else [],after if seat==0 else [],status.faces)
	_capture_frame()

func _on_augment(seat: int, id: int, caption: String, before: Array, after: Array) -> void:
	motion.show_augment(id, caption if seat == 0 else SEATS[seat] + " · " + caption,
		before if seat == 0 else [], after if seat == 0 else [])
	_capture_frame()

func _view() -> Dictionary:
	var revealed := [[],[],[],[]]
	for seat in range(1,4):
		if game.can_see_hand(0,seat):
			revealed[seat] = game.hands[seat]
	return {"stage":"finished" if game.phase == Round.Phase.FINISHED else "play", "seat":0,
		"number":game.number,"dealer":game.dealer,"listening_seats":game.powers.map(func(p): return p.get("listening",false)),
		"actor":game.actor(),"guarded":game.powers.map(func(p): return p.guarded),
		"bench":game.bench, "wildcard":game.wildcard, "wall":game.wall.size(), "last":game.last_play,
		"last_river_seat":game.last_river_seat, "counts":game.hands.map(func(h): return h.size()),
		"revealed":revealed, "melds":game.melds, "rivers":game.rivers, "flowers":game.flowers}

func _capture_frame() -> void:
	var view := _view().duplicate(true)
	var right := _right_draws()
	view.values = _hand_values(right)
	view.right_count = right.size()
	view.locks = _hand_locks(view.values)
	var event: Dictionary = motion.queue.back()
	var actor := int(view.last_river_seat) if event.kind==Motion.Kind.DISCARD else int(event.get("seat",0))
	event.owner = actor
	motion.attach_frame(view,actor>0)

func _show_tests() -> void:
	voice.stop()
	choosing_augment = true
	_refresh()

func _start_test(id: int) -> void:
	if normal_game == null:
		normal_game = game
		game = Round.new()
		game.bot_levels = normal_game.bot_levels.duplicate()
		game.rng.randomize()
		_connect_round(game)
	# A fresh selection replaces the complete trial build, including match bonuses.
	game.augment_pools[0].clear()
	game.powers[0].abilities.clear()
	game.augment = id
	choosing_augment = false
	_new_hand()

func _leave_tests() -> void:
	_clear_settlement()
	game = normal_game
	normal_game = null
	motion.reset()
	motion.wildcard = game.wildcard
	choosing_augment = false
	bench_target = -1
	win_options.clear()
	_refresh()

func _new_hand() -> void:
	voice.stop()
	_clear_settlement()
	pair_selection.clear()
	tray.game = game
	bench_target = -1
	tray.staged.clear()
	tray.pool_slot = -1
	win_options.clear()
	motion.reset()
	game.start_hand()
	_refresh()

func _continue_hand() -> void:
	if game.begin_carry():
		_clear_settlement()
		tray.staged.clear()
		_refresh()
	else:
		_new_hand()

func _apply_carry(skip: bool) -> void:
	if game.confirm_carry([] if skip else tray.staged):
		tray.staged.clear()
		_refresh()

func _clear_settlement() -> void:
	if settlement != null:
		remove_child(settlement)
		settlement.queue_free()
		settlement = null

func _on_deal(tiles: Array) -> void:
	if normal_game == null:
		hand_id = Store.new_id()
		receipt = {}
	_clear_settlement()
	motion.wildcard = game.wildcard
	var revealed := {}
	for seat in range(1, 4):
		if game.can_see_hand(0, seat):
			revealed[seat] = game.hands[seat].duplicate()
	motion.deal(tiles, game.dealer, _hand_locks(tiles), revealed)
	_capture_frame()

func _on_draw(seat: int, pickup: Array) -> void:
	var right := _right_draws()
	var values := _hand_values(right) if seat == 0 else []
	if seat != 0 and game.can_see_hand(0, seat):
		values = game.hands[seat].duplicate()
	var count: int = values.size() if seat == 0 else game.hands[seat].size()
	var locks := _hand_locks(values) if seat == 0 else PackedByteArray()
	motion.pickup(seat, values, count, pickup, pickup.size(), right.size(), locks)
	_capture_frame()

func _on_meld(seat: int, meld: Dictionary) -> void:
	var groups: Array = game.melds[seat]
	var index := groups.rfind(meld)
	motion.show_meld(seat, index, _seat_title(seat) + " · " + ACTIONS[meld.kind],
		meld, Layout.meld_slot(seat, groups, index))
	_capture_frame()

func _process(delta: float) -> void:
	if fans_open or choosing_augment or bench_target >= 0 or get_viewport().gui_is_dragging() or rules_open or not win_options.is_empty() or has_node("PhoneDialog"):
		return
	if settlement != null and settlement.visible:
		var in_limit_opening := not settlement.opening_fans.is_empty() and settlement.intro.visible
		settlement.advance(delta)
		if in_limit_opening and not settlement.intro.visible and not settlement.finished():
			_refresh()
		return
	if normal_game == null and not motion.actions_ready() and motion.elapsed==0 and delta>0:
		var step: Dictionary = motion.queue[0]
		var audible := is_visible_in_tree() and delta < float(step.duration)+float(step.get("hold",0.0))
		voice.step(step,audible,game.phase==Round.Phase.FINISHED and game.winner>=0)
	if motion.advance(delta):
		_refresh()
		return
	if motion.kind() != Motion.Kind.IDLE or game.phase == Round.Phase.FINISHED:
		return
	if tray.inline_active() or game.phase in [Round.Phase.CONVERT,Round.Phase.SUIT,Round.Phase.PLEDGE,Round.Phase.PREPARE,Round.Phase.SUPPLEMENT]:
		return
	if game.phase == Round.Phase.STARGAZE:
		if game.turn != 0:
			game.confirm_stargaze(range(game.wall_preview().size()))
			_refresh()
		return
	if game.phase == Round.Phase.DISCARD and game.turn == 0:
		if game.listening(0) and not waiting_self_win and not decisions.get("withdraw",false):
			_play_listen_tiles([game.drawn] if game.double_draws.is_empty() else game.double_draws, false)
		return
	if game.phase == Round.Phase.CLAIM and not local_claims.is_empty():
		return
	if game.phase == Round.Phase.CLAIM:
		_resolve({})
	elif game.bot_self_win():
		game.self_win()
		_refresh()
	else:
		var kongs := game.bot_kongs()
		if not kongs.is_empty():
			game.declare_kong(kongs[0])
		else:
			var first := game.bot_discard()
			if not game.double_draws.is_empty():
				var second := game.bot_discard(first)
				var n: int = game.hands[game.turn].size()
				var sources := [Layout.back_slot(game.turn,n-1,n),Layout.back_slot(game.turn,n-2,n)]
				_play_pair([first,second], sources)
				return
			var count: int = game.hands[game.turn].size()
			var slot := Layout.back_slot(game.turn, count - 1, count)
			if game.can_see_hand(0, game.turn):
				slot = Layout.revealed_slot(game.turn, game.hands[game.turn].find(first), count)
			_play_discard(first, slot)
			return
		_refresh()

func _resolve(choice: Dictionary, win_option := -1) -> void:
	var choices := {0:choice}
	for seat in range(1, 4):
		choices[seat] = game.bot_claim(seat)
	game.resolve(choices, {0:win_option})
	_refresh()

func _discard(button: HandTile) -> void:
	if game.listening(0): return
	if Phone.active and tray.inline_active():
		tray.tap_hand(button.tile)
		return
	if is_instance_valid(item_bar) and item_bar.active:
		var order := Layout.hand_order(game.hands[0], game.wildcard, _right_draws())
		item_bar.select_tile(order[button.get_meta("hand_index")],button.tile,game.wildcard,game.rivers[0])
		return
	if bench_target >= 0:
		_store_bench(button.tile, bench_target)
		return
	if game.phase == Round.Phase.CONVERT and motion.kind() == Motion.Kind.IDLE:
		if game.convert_to_wildcard(button.tile):
			_refresh()
		return
	if game.turn == 0 and game.phase == Round.Phase.DISCARD and motion.kind() == Motion.Kind.IDLE:
		if not game.double_draws.is_empty():
			var index: int = button.get_meta("hand_index")
			if pair_selection.has(index):
				pair_selection.erase(index)
				button.position.y += 15
			elif pair_selection.size() < 2:
				pair_selection.append(index)
				button.position.y -= 15
			_update_pair_submit()
			return
		if not button.confirm_tap():
			_set_hover(button.tile)
			return
		var source := button.face_rect()
		source.position += button.position
		_play_discard(button.tile, source, button.locked)

func _open_listen(choices: Array) -> void:
	var revealed := [[],[],[],[]]
	for seat in range(1,4):
		if game.can_see_hand(0,seat):
			revealed[seat] = game.hands[seat]
	var view := {"seat":0,"hand":game.hands[0],"melds":game.melds,"rivers":game.rivers,"revealed":revealed,
		"dealer":game.dealer,"number":game.number,"wildcard":game.wildcard,"scoring_joker":game.scoring_wildcard(0),"locks":game.locked_tiles,"meld_discard":game.meld_discard}
	var picker := ListenPicker.new()
	controls.add_child(picker)
	picker.start(view,choices,_right_draws(),font,_play_listen_tiles.bind(true))
	_set_hover(-1)

func _skill() -> void:
	SkillPicker.open(controls,Round.Technique.status(game,0,0),decisions.get("technique",{}),0,true,_decision)

func _decision(cmd: Dictionary) -> void:
	if cmd.op=="technique" and not cmd.tiles.is_empty():
		var record := _record_discard.bind(_discard_sources(cmd.tiles),false)
		game.tiles_discarded.connect(record,CONNECT_ONE_SHOT)
		if Round.Decisions.act(game,0,cmd.op,cmd.value,cmd.extra,cmd.tiles):
			pair_selection.clear()
			_refresh()
		else:
			game.tiles_discarded.disconnect(record)
		return
	if cmd.op=="guard":
		_play_listen_tiles(cmd.tiles,cmd.get("value",0)==1,true)
		return
	if cmd.op=="continue_listen":
		_play_listen_tiles([game.drawn] if game.double_draws.is_empty() else game.double_draws.duplicate(),false)
		return
	if Round.Decisions.act(game,0,cmd.op,cmd.get("value",-1),cmd.get("extra",-1),cmd.get("tiles",[]),cmd.get("card",-1)):
		pair_selection.clear()
		_refresh()

# Record at the discard signal, before any passive response goes on the queue.
func _record_discard(seat: int, tiles: Array, sources: Array, locked: bool) -> void:
	var n: int = game.rivers[seat].size()
	var companion := {}
	var visible_hand := game.can_see_hand(0,seat)
	if tiles.size()==2:
		companion = {"tile":tiles[1],"source":sources[1],"target":Layout.river_slot(seat,n-1,n),"from_player":visible_hand,"locked":false}
	motion.discard(tiles[0],sources[0],Layout.river_slot(seat,n-tiles.size(),n),visible_hand,locked,companion)
	_capture_frame()

func _discard_sources(tiles: Array) -> Array:
	var values := _hand_values()
	var sources := []
	for tile in tiles:
		var i := values.rfind(tile)
		if i >= 0:
			sources.append(Layout.hand_slot(i,values.size(),_right_draws().size()))
			values[i] = -1
		else:
			sources.append(Layout.bench_slot(maxi(0,game.bench.find(tile))))
	return sources

func _play_listen_tiles(tiles: Array, declare: bool, guard := false) -> void:
	var sources := _discard_sources(tiles)
	if tiles.size() == 1:
		_play_discard(tiles[0],sources[0],false,declare,guard)
	else:
		_play_pair(tiles.duplicate(),sources,declare,guard)

func _play_discard(tile: int, source: Rect2, locked_copy := false, declare := false, guard := false) -> void:
	var record := _record_discard.bind([source],locked_copy)
	game.tiles_discarded.connect(record,CONNECT_ONE_SHOT)
	var ok := Round.Decisions.act(game,0,"guard",int(declare),-1,[tile]) if guard else (game.declare_listen(0,[tile]) if declare else game.discard(tile,-1,locked_copy))
	if ok:
		_refresh()
	else:
		game.tiles_discarded.disconnect(record)

func _update_pair_submit() -> void:
	pair_submit.text = "打出两张（%d/2）" % pair_selection.size()
	pair_submit.disabled = pair_selection.size() != 2

func _discard_pair() -> void:
	var values := _hand_values()
	var tiles := pair_selection.map(func(i): return values[i])
	var sources := []
	for index in pair_selection:
		var source := Layout.hand_slot(index, values.size(), _right_draws().size())
		source.position.y -= 15
		sources.append(source)
	_play_pair(tiles, sources)

func _play_pair(tiles: Array, sources: Array, declare := false, guard := false) -> void:
	var record := _record_discard.bind(sources,false)
	game.tiles_discarded.connect(record,CONNECT_ONE_SHOT)
	var ok := Round.Decisions.act(game,0,"guard",int(declare),-1,tiles) if guard else (game.declare_listen(0,tiles) if declare else game.discard_pair(tiles))
	if not ok:
		game.tiles_discarded.disconnect(record)
		return
	pair_selection.clear()
	_refresh()

func _request_win(choice := {"kind":"win"}) -> void:
	win_claim = choice
	win_options = game.wildcard_win_options(0, choice.get("tile", -1))
	if win_options.is_empty():
		_confirm_win(-1)
	else:
		_refresh()

func _confirm_win(index: int) -> void:
	win_options.clear()
	if game.phase == Round.Phase.CLAIM:
		_resolve(win_claim, index)
	else:
		if game.turn == 0:
			game.self_win(index)
		_refresh()

func _cancel_win() -> void:
	win_options.clear()
	_refresh()

func _kong(choice: Dictionary) -> void:
	if game.turn == 0 and game.declare_kong(choice):
		pair_selection.clear()
		_refresh()

func _toggle_rules() -> void:
	rules_open = not rules_open
	_refresh()

func _open_fans() -> void:
	if fans_open:
		return
	book = FanBook.new()
	if not _unsaved():
		book.track(store.scored_fans())
	book.return_text = "返回选卡" if choosing_augment else "返回牌桌"
	book.from_rules = rules_open
	book.closed.connect(func():
		if rules_open and not book.back_to_rules:
			_toggle_rules()
		book = null
		_sync_settlement())
	add_child(book)
	_sync_settlement()

func _sync_settlement() -> void:
	if settlement != null:
		settlement.visible = not fans_open and not choosing_augment and not rules_open and game.phase == Round.Phase.FINISHED

func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and not event.echo and event.keycode==KEY_F1 and not has_node("PhoneDialog"):
		get_viewport().set_input_as_handled()
		_open_fans()

func _button(caption: String, rect: Rect2, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = caption
	b.position = rect.position
	b.size = rect.size
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size",26 if Phone.active else 18)
	if primary:
		Ink.primary_button(b)
	else:
		for state in ["normal","hover","pressed","focus","disabled"]:
			b.add_theme_stylebox_override(state,Ink.skin(state))
		for state in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
			b.add_theme_color_override(state,CREAM)
	b.pressed.connect(action)
	controls.add_child(b)
	return b

func _refresh() -> void:
	waiting_self_win = false
	item_bar = null
	tray.game = game
	_set_hover(-1)
	for child in controls.get_children():
		controls.remove_child(child)
		child.queue_free()
	motion.present(_view())
	var busy := not motion.actions_ready()
	decisions = {} if busy else Round.Decisions.view(game,0)
	decisions.merge({"hand":game.hands[0],"locks":game.locked_tiles,"meld_discard":game.meld_discard,
		"pair":game.double_draws,"wildcard":game.wildcard})
	_sync_settlement()
	local_claims = [] if busy else game.claims(0)
	motion.visible = not choosing_augment and not rules_open and win_options.is_empty()
	felt.update_scene(settlement==null,motion.visible and (not Phone.active or local_claims.is_empty()))
	queue_redraw()
	if choosing_augment:
		var panel := AugmentPanel.new()
		panel.font = font
		panel.chosen.connect(_start_test)
		panel.guide_requested.connect(_open_fans)
		panel.closed.connect(func(): choosing_augment = false; _refresh())
		controls.add_child(panel)
		if normal_game != null:
			_button("返回普通牌局",Rect2(1164+Phone.extra,21,237,75) if Phone.active else Rect2(1160,48,210,44),_leave_tests)
		return
	if not win_options.is_empty():
		var picker := WinPicker.new()
		picker.options = win_options
		picker.font = font
		picker.heading = heading
		picker.wildcard = game.wildcard
		picker.winning_tile = game.drawn if game.phase == Round.Phase.DISCARD else win_claim.get("tile", game.offered)
		picker.method = "自摸" if game.phase == Round.Phase.DISCARD else ("抢杠胡" if game.rob_kong else "点胡")
		controls.add_child(picker)
		_button("返回牌桌",WinPicker.cancel_rect(),_cancel_win)
		var confirm := _button("按此牌型胡牌",WinPicker.confirm_rect(),func(): _confirm_win(picker.selected),true)
		picker.selection_changed.connect(func(available: bool): confirm.disabled = not available)
		return
	if rules_open:
		if Phone.active:
			_button("完整番表",Rect2(427,757,272,78),_open_fans)
			_button("返回牌桌",Rect2(741,757,272,78),_toggle_rules,true)
		else:
			_button("完整番表", Rect2(515, 643, 190, 48), _open_fans)
			_button("返回牌桌", Rect2(735, 643, 190, 48), _toggle_rules, true)
		return
	if game.phase == Round.Phase.FINISHED and not busy and settlement == null:
		if normal_game == null:
			voice.standard_result(game)
		settlement = Settlement.new()
		settlement.game = game
		for seat in range(1,4):
			settlement.seat_titles[seat] = _seat_title(seat)
		settlement.account_text = _account_text()
		settlement.font = font
		settlement.heading = heading
		add_child(settlement)
		move_child(settlement, controls.get_index())
		settlement.completed.connect(_refresh)
	if settlement != null and not settlement.opening_fans.is_empty() and settlement.intro.visible:
		_button("跳过动画",Settlement.next_button(),settlement.finish)
		return
	var test_title := "测试模式" if normal_game == null else "重选海克斯"
	if Phone.active:
		var edge := Phone.bounds().end.x-25
		_button("主菜单",Rect2(edge-138,9,138,72),_leave_table)
		_button("玩法说明",Rect2(edge-313,9,160,72),_toggle_rules)
		_button("番型表",Rect2(edge-438,9,112,72),_open_fans)
		_button(test_title,Rect2(edge-586,9,135,72),_show_tests).disabled = _unsaved()
	else:
		var home := Rect2(80,812,170,50) if settlement != null else Rect2(1268,861,120,35)
		_button("主菜单",home,_leave_table)
		_button("番型表",Rect2(1160,20,96,41),_open_fans)
		_button("玩法说明",Rect2(1266,20,122,41),_toggle_rules)
		_button(test_title,Rect2(742,20,122,41),_show_tests).disabled = _unsaved()
	if game.phase == Round.Phase.FINISHED and not busy:
		if settlement.payment_visible:
			if _unsaved():
				_button("重试保存",Settlement.next_button(),_retry_save,true)
			else:
				_button("开始下一局",Settlement.next_button(),_continue_hand,true)
		elif settlement.finished():
			_button("下一步",Settlement.next_button(),func(): settlement.show_payment(); _refresh(),true)
		else:
			_button("跳过动画",Settlement.next_button(),settlement.finish)
		return
	var has_bench := game.has_ability(0,"bench")
	var can_store := has_bench and not busy and not game.listening(0) and game.phase in [Round.Phase.DISCARD,Round.Phase.CLAIM]
	var draggable := can_store or (not busy and not game.listening(0) and tray.inline_active())
	if draggable or has_bench:
		tray.hand_drop_zone(controls)
	_make_hand(draggable)
	if has_bench:
		_make_bench(can_store)
	if Augments.ITEMS.has(game.augment):
		item_bar = ItemBar.new()
		item_bar.configure(game.augment, game.item_wait(0,game.augment), not busy and not game.listening(0) and game.phase == Round.Phase.DISCARD and game.turn == 0)
		if not Phone.active:
			item_bar.position = Vector2(705,855)
			item_bar.size = Vector2(540,40)
		item_bar.used.connect(func(source, target): game.use_item(source, target); _refresh())
		Decision.connect_item(item_bar,controls,decisions,_decision)
		item_bar.selecting.connect(func():
			for tile in controls.get_children():
				if tile is HandTile and tile.armed:
					tile.armed = false
			_set_hover(-1))
		controls.add_child(item_bar)
	if Phone.active:
		felt.weather.reserve_edges(has_bench,item_bar!=null)
	if busy:
		return
	if Decision.pending(controls,decisions,_decision):
		return
	if game.phase == Round.Phase.STARGAZE and game.turn == 0:
		var order := Stargaze.new()
		order.caption = Augments.title_for(game.cards_for(0),"reorder","观星")
		order.choose_one = Augments.trait_for(game.ability(0,"reorder"),"reorder").get("take_first",false)
		order.tiles = game.wall_preview()
		order.wildcard = game.wildcard
		order.confirmed.connect(func(indices): game.confirm_stargaze(indices); _refresh())
		controls.add_child(order)
		return
	if tray.inline_active():
		tray.populate(controls,font)
		var accept := Rect2(1156+Phone.extra,639,248,77) if Phone.active else Rect2(1190,687,192,48)
		var skip := Rect2(1002+Phone.extra,639,137,77) if Phone.active else Rect2(1064,687,112,48)
		if game.phase == Round.Phase.REFORGE:
			_button("跳过",skip,_apply_reforge.bind(true))
			_button("变形",accept,_apply_reforge.bind(false),true).disabled = tray.staged.is_empty()
		elif game.phase == Round.Phase.CARRY:
			_button("跳过",skip,_apply_carry.bind(true))
			_button("带入下一盘",accept,_apply_carry.bind(false),true).disabled = tray.staged.size() != tray.selection_limit()
		else:
			_button("完成交换",accept,_finish_exchange,true).disabled = game.needs_exchange_draw()
		return
	if bench_target >= 0:
		return
	var actions := []
	if game.phase == Round.Phase.CLAIM and not local_claims.is_empty():
		for option in local_claims:
			var caption: String = ACTIONS[option.kind]
			if option.kind == "chow":
				caption += " " + str(option.first % 9 + 1) + str(option.first % 9 + 2) + str(option.first % 9 + 3)
			if option.has("tile"):
				caption += " " + Tiles.title(option.tile)
			var action := _request_win.bind(option) if option.kind == "win" else _resolve.bind(option)
			actions.append([caption, action, option.kind == "win", _option_tiles(option)])
		actions.append(["过", _resolve.bind({}), false, []])
	elif game.phase == Round.Phase.DISCARD and game.turn == 0:
		var choices := game.listen_discards(0)
		decisions.listen_discards = choices
		decisions.win = game.can_self_win()
		var skill := Round.Technique.status(game,0,0)
		if not skill.is_empty():
			actions.append([skill.name+(" · "+SkillPicker.remaining(skill) if skill.used else ""),_skill,false,[]])
		for entry in Decision.actions(controls,decisions,_decision):
			actions.append([entry[0],entry[1],false,[]])
		if not choices.is_empty():
			actions.append(["听牌", _open_listen.bind(choices), false, []])
		if decisions.win:
			if game.listening(0):
				waiting_self_win = true
				var pickup := [game.drawn] if game.double_draws.is_empty() else game.double_draws
				actions.append(["跳过自摸",_play_listen_tiles.bind(pickup,false),false,[]])
			actions.append(["自摸胡牌", _request_win, true, []])
		for option in game.own_kongs():
			actions.append([ACTIONS[option.kind], _kong.bind(option), false, _option_tiles(option)])
	var pair := not game.listening(0) and not game.double_draws.is_empty() and game.turn == 0 and game.phase == Round.Phase.DISCARD
	if Phone.active:
		var row := Art.phone_actions(controls)
		if pair:
			pair_submit = _button("",Rect2(),_discard_pair,true)
			pair_submit.reparent(row,false)
			_update_pair_submit()
			Art.phone_action(pair_submit,font)
		for item in actions:
			var b := _button(item[0],Rect2(),item[1],item[2])
			b.reparent(row,false)
			Art.phone_action(b,font,item[3])
		return
	if pair:
		pair_submit = _button("", Rect2(1186,687,198,48), _discard_pair, true)
		_update_pair_submit()
	var right := 1177.0 if not game.double_draws.is_empty() else 1384.0
	var y := 687.0
	actions.reverse()
	for item in actions:
		var width := maxf(66.0, font.get_string_size(item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 26)
		var faces: Array = item[3]
		var face_width := faces.size() * 26.0
		width += face_width
		if right - width < 45:
			right = 1384.0
			y -= 55
		right -= width
		var button := _button(item[0], Rect2(right, y, width, 48), item[1], item[2])
		if not faces.is_empty():
			for state in ["normal", "hover", "pressed"]:
				button.get_theme_stylebox(state).content_margin_left = 10
			Art.add_claim_preview(button, faces)
		right -= 9

func _option_tiles(option: Dictionary) -> Array:
	return Art.claim_tiles(option,game.offered)

func _ordered_hand(seat: int, right: Array = []) -> Array:
	var hand: Array = tray.hand_pool() if seat == 0 and game.phase == Round.Phase.CARRY else game.hands[seat]
	return Layout.hand_order(hand, game.wildcard, right).map(func(i): return hand[i])

func _right_draws() -> Array:
	if game.phase != Round.Phase.DISCARD or game.turn != 0 or game.dance_can_self_draw:
		return []
	if game.hands[0].count(game.drawn) <= game.bench.count(game.drawn):
		return []
	var separate_single := game.drawn != game.wildcard or game.has_ability(0,"double_draw")
	return Layout.right_draws(game.hands[0], game.drawn, game.double_draws, game.supplement_for_pair, separate_single)

func _hand_values(right: Array = _right_draws()) -> Array:
	var values := _ordered_hand(0, right)
	if tray.selecting_tiles():
		for face in tray.staged:
			values.erase(face)
	for face in game.bench:
		if face >= 0:
			values.erase(face)
	return values

func _hand_locks(values: Array) -> PackedByteArray:
	var flags := PackedByteArray()
	flags.resize(values.size())
	if not game.locked_tiles.is_empty() and not values.is_empty():
		# Opening gifts precede equal free copies. Later draws use the last equal slot.
		var remaining := game.locked_tiles.duplicate()
		for i in range(values.size()):
			var index := remaining.find(values[i])
			if index >= 0:
				flags[i] = 1
				remaining.remove_at(index)
	return flags

func _make_hand(draggable: bool) -> void:
	if motion.animates_hand():
		return
	var right := _right_draws()
	var values := _hand_values(right)
	var right_count := right.size()
	var locks := _hand_locks(values)
	if not motion.actions_ready() and motion.shown.has("values"):
		values = motion.shown.values
		right_count = motion.shown.right_count
		locks = motion.shown.locks
	var recommended := game.recommended_discards(0) if motion.kind() == Motion.Kind.IDLE else []
	for index in range(values.size()):
		var slot := Layout.hand_slot(index, values.size(), right_count)
		var b := HandTile.new()
		b.set_meta("hand_index", index)
		if pair_selection.has(index) and not game.double_draws.is_empty():
			slot.position.y -= 15
		b.tile = values[index]
		b.is_wildcard = b.tile == game.wildcard
		b.recommended = recommended.has(b.tile)
		b.locked = locks[index] != 0
		b.add_theme_font_override("font", font)
		b.playable = not game.listening(0) and game.turn == 0 and game.phase == Round.Phase.DISCARD and motion.kind() == Motion.Kind.IDLE
		if b.locked and not game.meld_discard:
			b.playable = false
		if b.playable:
			b.risk_mark = Decision.risk_mark(decisions.get("risk",{}),b.tile)
		if bench_target >= 0 or (game.phase == Round.Phase.CONVERT and motion.kind() == Motion.Kind.IDLE):
			b.playable = true
		b.disabled = not (b.playable or draggable)
		b.position = slot.position - Vector2(0, 7)
		b.size = slot.size + Vector2(0, 15)
		b.accessibility_name = Tiles.title(b.tile) + (" · 癞子" if b.is_wildcard else "")
		if not Phone.active:
			b.tooltip_text = b.accessibility_name
		b.pressed.connect(_discard.bind(b))
		if draggable:
			tray.bind_tile(b,AugmentTray.Area.HAND,b.tile)
		elif game.has_ability(0,"bench"):
			tray.bind_tile(b,AugmentTray.Area.HAND,-1)
		controls.add_child(b)
		if draggable:
			b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_update_hover()

func _on_tray_changed() -> void:
	bench_target = -1
	_refresh()

func _apply_reforge(skip: bool) -> void:
	if game.reforge([] if skip else tray.staged):
		tray.staged.clear()
		_refresh()

func _finish_exchange() -> void:
	if game.finish_exchange():
		tray.pool_slot = -1
		_refresh()

func _store_bench(face: int, slot: int) -> void:
	if game.set_bench(slot,face):
		bench_target = -1
		_refresh()

func _bench_click(slot: int) -> void:
	if game.bench[slot] >= 0:
		if game.turn == 0 and game.phase == Round.Phase.CONVERT and motion.kind() == Motion.Kind.IDLE:
			if game.convert_to_wildcard(game.bench[slot],slot):
				_refresh()
		else:
			_store_bench(-1,slot)
	else:
		bench_target = -1 if bench_target == slot else slot
		_refresh()

func _make_bench(can_store: bool) -> void:
	for i in range(2):
		var face: int = game.bench[i]
		var b := _button("选牌" if i == bench_target else "＋",Layout.bench_slot(i),_bench_click.bind(i))
		b.disabled = face < 0 and not can_store
		if not Phone.active:
			b.tooltip_text = "点击变为癞子，拖回手牌可取回" if game.phase == Round.Phase.CONVERT and game.turn == 0 and motion.kind() == Motion.Kind.IDLE and face >= 0 else "手牌可拖入或拖回，只有留在栏内的牌会变形。"
		var shown_face := motion.bench_face(i,face)
		if shown_face >= 0:
			b.text = ""
		if shown_face >= 0 and not motion.bench_flips.has(i):
			b.draw.connect(func():
				var rect := Layout.bench_face()
				Art.face(b,rect,shown_face)
				if shown_face == game.wildcard:
					Art.wildcard_corner(b,font,rect))
		if not b.disabled:
			tray.bind_tile(b,AugmentTray.Area.BENCH,face,i)

func _input(event: InputEvent) -> void:
	if not Phone.active and event is InputEventMouse:
		pointer_on_table = make_input_local(event).position
		_update_hover()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		pointer_on_table = Vector2(-1, -1)
		_update_hover()

func _update_hover() -> void:
	if Phone.active:
		return
	for child in controls.get_children():
		if child is ListenPicker:
			_set_hover(child.face_at(pointer_on_table))
			return
		if child is HandTile and child.visible and child.get_rect().has_point(pointer_on_table):
			_set_hover(child.tile)
			return
	_set_hover(-1)

func _set_hover(tile: int) -> void:
	if tile != hovered_face:
		hovered_face = tile
		motion.hovered_face = tile
		motion.queue_redraw()
		queue_redraw()

func _draw() -> void:
	if settlement != null:
		if rules_open:
			draw_rect(Phone.screen,Color("#102b25"))
			_draw_rules_overlay()
		return
	Felt.masthead(self,heading)
	if Phone.active:
		Felt.phone_header(self,font,"%s风圈 · 第 %d 局 · %s坐庄" % [Tiles.WINDS[game.round_wind()],game.number,SEATS[game.dealer]],game.wildcard,game.scoring_wildcard(0)<0)
	else:
		Art.label(self, font, Vector2(294, 51), "标准场 · 每局结算" if normal_game == null else Augments.CARDS[game.augment].title, 18, Art.DIM)
		if game.wildcard >= 0:
			Art.face(self, Rect2(513, 14, 35, 48), game.wildcard)
			Art.label(self, font, Vector2(560, 50), ("已封印 · " if game.scoring_wildcard(0)<0 else "本局癞子 · ") + Tiles.title(game.wildcard), 19, Art.GOLD)
		Art.label(self, font, Vector2(874, 51), "%s风圈 · 第 %02d 局  /  %s坐庄" % [Tiles.WINDS[game.round_wind()], game.number, SEATS[game.dealer]], 18, Art.GOLD, 267, HORIZONTAL_ALIGNMENT_RIGHT)
	if not (motion.actions_ready() and tray.inline_active()):
		felt.compass(self,font,motion.shown.wall,game.dealer,-1 if game.phase == Round.Phase.FINISHED else motion.active_seat())
	for seat in range(1,4):
		_draw_opponent(seat,Layout.seat_pos(seat))
	motion.paint_tiles(self,game.phase == Round.Phase.CARRY)
	var human_turn := game.turn == 0 and game.phase == Round.Phase.DISCARD
	var status := "等待出牌"
	if not motion.actions_ready():
		status = motion.caption()
	elif game.phase == Round.Phase.FINISHED:
		status = "本局结束"
	elif game.phase == Round.Phase.EXCHANGE:
		status = Augments.CARDS[game.augment].title + " · 换牌中"
	elif game.phase == Round.Phase.STARGAZE:
		status = Stargaze.hint(game.ability(0,"reorder"))
	elif game.phase == Round.Phase.CARRY:
		status = Augments.CARDS[game.augment].title+" · 留牌"
	elif game.phase == Round.Phase.CONVERT:
		status = Augments.CARDS[game.augment].title+" · 选牌"
	elif game.phase == Round.Phase.REFORGE:
		status = "起手变形"
	elif not local_claims.is_empty():
		status = "请选择操作"
	elif game.pass_locked(0):
		status = "已锁手 · 仅可自摸"
	elif game.listening(0):
		status = "已听牌 · 可撤听或继续" if decisions.get("withdraw",false) else "已听牌 · 等待胡牌"
	elif human_turn:
		status = Decision.discard_hint(decisions) if decisions.has("claim_notice") or decisions.has("risk") else "请出牌"
	elif game.phase == Round.Phase.CLAIM:
		status = "等待应牌"
	if Phone.active:
		_phone_status(status,human_turn)
		if rules_open:
			_draw_rules_overlay()
		return
	Felt.prompts(self,font,motion.shown.last,status,human_turn or not local_claims.is_empty())
	Art.label(self, heading, Vector2(55, 725), "我的手牌", 30, CREAM)
	if game.has_ability(0,"bench") and motion.bench_flips.is_empty():
		Art.label(self,font,Vector2(43,755),"备战席",15,Art.DIM)
	if normal_game and game.phase != Round.Phase.EXCHANGE:
		var progress := Round.Effects.progress(game,0)
		Art.label(self,font,Vector2(670,722),progress.get(str(game.augment),""),17,Art.GOLD,626)
	Art.label(self, font, Vector2(205, 723), "%s · %d 花 · %d 分" % [game.seat_name(0).left(2), game.flowers[0].size(), game.scores[0]], 18, Art.GOLD)
	if human_turn and not game.listening(0) and motion.kind() == Motion.Kind.IDLE:
		var hint := "点击一张手牌打出"
		if not game.double_draws.is_empty():
			hint = "杠补%s · 选两张打出" % Tiles.title(game.drawn) if game.supplement_for_pair else "摸入%s、%s · 选两张打出" % [Tiles.title(game.double_draws[0]), Tiles.title(game.double_draws[1])]
		Art.label(self, font, Vector2(420, 722), hint, 17, Art.DIM)
	elif game.phase == Round.Phase.EXCHANGE:
		var hint := "从摸牌区拖一张到手牌" if game.needs_exchange_draw() else "将一张牌拖到对区的目标牌上交换"
		Art.label(self,font,Vector2(420,722),hint,18,Art.DIM)
	elif game.phase == Round.Phase.REFORGE:
		Art.label(self,font,Vector2(420,722),"拖入最多 %d 张，拖回手牌可撤选"%game.reforge_limit(),18,Art.DIM)
	elif game.phase == Round.Phase.CARRY:
		Art.label(self,font,Vector2(420,722),"从手牌和副露中拖入五张，带到下一盘",18,Art.DIM)
	elif game.phase == Round.Phase.CONVERT:
		Art.label(self,font,Vector2(420,722),"点击手牌或备战席的牌变为癞子" if game.has_ability(0,"bench") else "点击一张手牌，变为本局癞子",18,Art.DIM)
	if rules_open:
		_draw_rules_overlay()

func _phone_status(status: String, human_turn: bool) -> void:
	var x := 40-Phone.extra
	if game.has_ability(0,"bench"):
		Art.label(self,font,Vector2(x+14,133),"备战席",22,Art.DIM)
	if motion.actions_ready():
		if bench_target >= 0:
			status = "点选要放入备战席的手牌"
		elif game.phase == Round.Phase.EXCHANGE:
			status = "点一张摸入手牌" if game.needs_exchange_draw() else ("点要换出的手牌" if tray.pool_slot>=0 else "先选换牌区，再选手牌")
		elif game.phase == Round.Phase.REFORGE:
			status = "点选最多 %d 张，再确认变形"%game.reforge_limit()
		elif game.phase == Round.Phase.CARRY:
			status = "点选五张带入下一盘"
		elif game.phase == Round.Phase.CONVERT:
			status = "点选一张牌变为癞子"
		elif human_turn and not game.listening(0) and not decisions.has("risk") and not decisions.has("claim_notice"):
			status = "点选手牌，再点同一张打出" if game.double_draws.is_empty() else "选两张手牌，一起打出"
	Felt.prompts(self,font,motion.shown.last,status,human_turn or not local_claims.is_empty())
	var info := "%s · %d 花 · %d 分" % [game.seat_name(0).left(2),game.flowers[0].size(),game.scores[0]]
	Art.label(self,font,Vector2(x,670 if normal_game else 686),info,26,Art.GOLD,312)
	if normal_game:
		var title: String = Augments.CARDS[game.augment].title
		if game.has_ability(0,"add_counter") or game.has_ability(0,"chow_from"):
			var progress: String = Round.Effects.progress(game,0).get(str(game.augment),"")
			if not progress.is_empty():
				title = progress
		elif game.has_ability(0,"final_exchange"):
			title += " · 已停摸" if game.dance_finished else " · %d / %d" % [game.active_draws,Augments.trait_for(game.augment,"final_exchange").draw]
		elif game.has_ability(0,"add_bonus"):
			title += " · +%d 番" % game.powers[0].bonus
		else:
			title = Round.Effects.progress(game,0).get(str(game.augment),title)
		Art.label(self,font,Vector2(x,705),title,23,Art.DIM,312)

func _draw_rules_overlay() -> void:
	if Phone.active:
		draw_rect(Phone.screen,Color("#031416dc"))
		Ink.panel(self,Rect2(94,30,1252,840),Ink.INK,Ink.GOLD)
		Art.label(self,heading,Vector2(168,114),"牌桌玩法",43,CREAM)
		Ink.rule(self,Vector2(720,143),554,Ink.LINE)
		_draw_rule_lines()
		return
	_draw_rules()

func _seat_title(seat: int) -> String:
	return SEATS[0] if seat==0 else Round.bot_name(SEATS[seat],game.bot_levels[seat])

func _draw_opponent(seat: int, pos: Vector2) -> void:
	var active: bool = seat == motion.active_seat() and game.phase != Round.Phase.FINISHED
	var text := "%s  %s  %d花  %d分" % [_seat_title(seat), game.seat_name(seat), motion.shown.flowers[seat].size(), game.scores[seat]]
	Felt.opponent(self,font,pos,text,active)

func _draw_rules() -> void:
	draw_rect(Rect2(0,0,1440,900), Color(0.02,0.06,0.05,0.80))
	Ink.panel(self,Rect2(360,149,720,570))
	Art.label(self, heading, Vector2(414, 227), "牌桌玩法", 39, CREAM)
	_draw_rule_lines()

func _draw_rule_lines() -> void:
	var lines := [
		["用牌", "144 张，含八张花。摸花亮出并从牌尾补牌。"],
		["癞子", "胡牌时可代任意牌，选定和法后按其番数结算。吃碰杠按原牌面。"],
		["出牌", "轮到你时自动摸牌，点击一张手牌打出。"],
		["应牌", "上家弃牌可吃，任意一家弃牌可碰、明杠或胡。"],
		["杠牌", "支持暗杠、明杠、补杠。杠后从牌尾补摸，可抢补杠。"],
		["胡牌", "普通和型、七对、十三幺、不靠和组合龙等，均须够番。"],
		["优先", "胡优先于碰、杠，再到吃。同优先级按出牌者下家起算。"],
		["番数", "1 番起和，困难人机会按局势决定是否胡牌。每花另加 1 番。" if game.hard_bot(1) else "玩家 1 番起和，一般人机总番至少 8 番。每花另加 1 番。"],
		["圈风", "每四盘换圈，依次为东、南、西、北。"],
		["积分", "未和者各付底分 8。自摸三家另付番分，点胡由放铳者另付。"]
	]
	if Phone.active:
		lines[2][1] = "自动摸牌。点选手牌，再点同一张打出。点其他牌可改选。"
		lines.insert(3,["听牌","点听牌，再点高亮牌查看听张。再次点选同一张确认。"])
		for i in range(lines.size()):
			var baseline := 191+i*51
			Art.label(self,font,Vector2(169,baseline),lines[i][0],27,Art.GOLD)
			Art.label(self,font,Vector2(283,baseline),lines[i][1],26,CREAM,986)
		return
	for i in range(lines.size()):
		var y := 263 + i * 39
		Art.label(self, font, Vector2(415,y), lines[i][0], 18, Art.GOLD)
		Art.label(self, font, Vector2(486,y), lines[i][1], 17, CREAM)
