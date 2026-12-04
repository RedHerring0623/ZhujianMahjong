extends Control

const ListenPicker = preload("res://ui/listen_picker.gd")
var waiting_self_win := false
const ItemBar = preload("res://ui/item_bar.gd")
var item_bar: ItemBar
const Round = preload("res://game/round.gd")
const Tiles = preload("res://game/tiles.gd")
const Art = preload("res://ui/art.gd")
const HandTile = preload("res://ui/hand_tile.gd")
const Motion = preload("res://ui/table_motion.gd")
const WinPicker = preload("res://ui/win_picker.gd")
const Stargaze = preload("res://ui/stargaze.gd")
const Settlement = preload("res://ui/settlement.gd")
const Layout = preload("res://ui/table_layout.gd")
const Guide = preload("res://game/fan_guide.gd")
const Augments = preload("res://game/augments.gd")
const AugmentPanel = preload("res://ui/augment_panel.gd")
const AugmentTray = preload("res://ui/augment_tray.gd")
const SEATS := ["我", "右家", "对家", "左家"]
const ACTIONS := {"win":"胡牌", "pung":"碰", "kong":"明杠", "chow":"吃", "concealed":"暗杠", "added":"补杠"}
const CREAM := Color("#f0ebd9")

var game := Round.new()
var font := SystemFont.new()
var heading := SystemFont.new()
var controls := Control.new()
var motion := Motion.new()
var felt := preload("res://ui/table_felt.gd").new()
var rules_open := false
var fans_open := false
var delay := 0.0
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
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "PingFang SC", "Noto Sans CJK SC"])
	heading.font_names = PackedStringArray(["STZhongsong", "SimSun", "Noto Serif CJK SC"])
	add_child(controls)
	controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	controls.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(motion)
	motion.font = font
	tray.changed.connect(_on_tray_changed)
	_connect_round(game)
	game.rng.randomize()
	_new_hand()
	if get_tree().get_meta("open_hex_test", false):
		get_tree().remove_meta("open_hex_test")
		_show_tests()

func _connect_round(round_state: Round) -> void:
	round_state.opening_dealt.connect(_on_deal)
	round_state.tiles_drawn.connect(_on_draw)
	round_state.meld_formed.connect(_on_meld)
	round_state.augment_triggered.connect(func(seat, id, caption, before, after):
		if seat == 0:
			motion.show_augment(id, caption, before, after))

func _show_tests() -> void:
	choosing_augment = true
	_refresh()

func _start_test(id: int) -> void:
	if normal_game == null:
		normal_game = game
		game = Round.new()
		game.rng.randomize()
		_connect_round(game)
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
	pair_selection.clear()
	tray.game = game
	bench_target = -1
	tray.staged.clear()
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
	_clear_settlement()
	motion.wildcard = game.wildcard
	var revealed := {}
	for seat in range(1, 4):
		if game.can_see_hand(0, seat):
			revealed[seat] = game.hands[seat].duplicate()
	motion.deal(tiles, game.dealer, _hand_locks(tiles), revealed)

func _on_draw(seat: int, pickup: Array) -> void:
	var right := _right_draws()
	var values := _hand_values(right) if seat == 0 else []
	if seat != 0 and game.can_see_hand(0, seat):
		values = game.hands[seat].duplicate()
		if pickup.size() == 2:
			for face in pickup:
				values.erase(face)
			values.append_array(pickup)
	var count: int = values.size() if seat == 0 else game.hands[seat].size()
	var indices := range(count - pickup.size(), count)
	if pickup.size() == 1 and not values.is_empty():
		indices[0] = values.rfind(pickup[0])
	motion.draw_tiles(seat, values, count, indices, right.size(), _hand_locks(values))

func _on_meld(seat: int, meld: Dictionary) -> void:
	var groups: Array = game.melds[seat]
	var index := groups.rfind(meld)
	motion.show_meld(seat, index, SEATS[seat] + " · " + ACTIONS[meld.kind],
		meld, Layout.meld_slot(seat, groups, index))

func _process(delta: float) -> void:
	if choosing_augment or bench_target >= 0 or get_viewport().gui_is_dragging() or rules_open or not win_options.is_empty():
		return
	if settlement != null and settlement.visible:
		settlement.advance(delta)
		return
	if motion.kind() == Motion.Kind.DEAL and motion.elapsed < Motion.SORT_START and motion.elapsed + delta >= Motion.SORT_START:
		queue_redraw()
	if motion.advance(delta):
		_refresh()
		return
	if motion.kind() != Motion.Kind.IDLE or game.phase == Round.Phase.FINISHED:
		return
	if tray.inline_active() or game.phase == Round.Phase.CONVERT:
		return
	if game.phase == Round.Phase.STARGAZE:
		if game.turn != 0:
			game.confirm_stargaze(range(game.wall_preview().size()))
			_refresh()
		return
	if game.phase == Round.Phase.DISCARD and game.turn == 0:
		if game.listening(0) and not waiting_self_win:
			_play_listen_tiles([game.drawn] if game.double_draws.is_empty() else game.double_draws, false)
		return
	if game.phase == Round.Phase.CLAIM and not local_claims.is_empty():
		return
	delay -= delta
	if delay > 0:
		return
	if game.phase == Round.Phase.CLAIM:
		_resolve({})
	elif game.can_self_win(Round.BOT_MIN_FAN):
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
	if is_instance_valid(item_bar) and item_bar.active:
		var order := Layout.hand_order(game.hands[0], game.wildcard, _right_draws())
		item_bar.select_tile(order[button.get_meta("hand_index")], button.tile, game.wildcard)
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
		var source := button.face_rect()
		source.position += button.position
		_play_discard(button.tile, source, button.locked)

func _open_listen(choices: Array) -> void:
	var revealed := [[],[],[],[]]
	for seat in range(1,4):
		if game.can_see_hand(0,seat):
			revealed[seat] = game.hands[seat]
	var view := {"seat":0,"hand":game.hands[0],"melds":game.melds,"rivers":game.rivers,"revealed":revealed,
		"dealer":game.dealer,"number":game.number,"wildcard":game.wildcard,"locks":game.locked_tiles,"meld_discard":game.meld_discard}
	var picker := ListenPicker.new()
	controls.add_child(picker)
	picker.start(view,choices,_right_draws(),font,_play_listen_tiles.bind(true))
	_set_hover(-1)

func _play_listen_tiles(tiles: Array, declare: bool) -> void:
	var values := _hand_values()
	var sources := []
	for tile in tiles:
		var i := values.rfind(tile)
		if i >= 0:
			sources.append(Layout.hand_slot(i,values.size(),_right_draws().size()))
			values[i] = -1
		else:
			sources.append(Rect2(41+66*maxi(0,game.bench.find(tile)),765,58,81))
	if tiles.size() == 1:
		_play_discard(tiles[0],sources[0],false,declare)
	else:
		_play_pair(tiles.duplicate(),sources,declare)

func _play_discard(tile: int, source: Rect2, locked_copy := false, declare := false) -> void:
	if (game.declare_listen(0,[tile]) if declare else game.discard(tile, -1, locked_copy)):
		var count: int = game.rivers[game.turn].size()
		motion.discard(tile, source, Layout.river_slot(game.turn, count - 1, count), game.can_see_hand(0, game.turn), locked_copy)
		_refresh()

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

func _play_pair(tiles: Array, sources: Array, declare := false) -> void:
	if not (game.declare_listen(0,tiles) if declare else game.discard_pair(tiles)):
		return
	pair_selection.clear()
	var seat := game.turn
	var count: int = game.rivers[seat].size()
	var visible_hand := game.can_see_hand(0, seat)
	var companion := {"tile":tiles[1], "source":sources[1], "target":Layout.river_slot(seat,count-1,count),
		"from_player":visible_hand, "locked":false}
	motion.discard(tiles[0], sources[0], Layout.river_slot(seat,count-2,count), visible_hand, false, companion)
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
	fans_open = false
	_refresh()

func _toggle_fans() -> void:
	fans_open = not fans_open
	_refresh()

func _button(caption: String, rect: Rect2, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = caption
	b.position = rect.position
	b.size = rect.size
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 18)
	for state in ["normal", "hover", "pressed", "focus"]:
		var skin := StyleBoxFlat.new()
		skin.set_corner_radius_all(7)
		skin.set_border_width_all(1)
		skin.border_color = Art.GOLD if state == "focus" or primary else Art.LINE
		skin.bg_color = (Art.GOLD if state == "normal" else Color("#edcf8d")) if primary else (Color("#193b32") if state == "normal" else Color("#2a5145"))
		if state == "focus":
			skin.draw_center = false
		b.add_theme_stylebox_override(state, skin)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(state, Color("#1d382d") if primary else CREAM)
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
	var busy := motion.kind() != Motion.Kind.IDLE
	if settlement != null:
		settlement.visible = not choosing_augment and not rules_open and game.phase == Round.Phase.FINISHED
	local_claims = [] if busy else game.claims(0)
	delay = 0.55 if game.phase == Round.Phase.CLAIM else 0.8
	motion.visible = not choosing_augment and not rules_open and win_options.is_empty()
	motion.marker = Rect2()
	var latest := game.last_river_seat
	if latest >= 0 and motion.kind() != Motion.Kind.DISCARD and game.phase != Round.Phase.FINISHED:
		var count: int = game.rivers[latest].size()
		if count > 0:
			motion.marker = Layout.river_slot(latest, count - 1, count)
	motion.queue_redraw()
	queue_redraw()
	if choosing_augment:
		var panel := AugmentPanel.new()
		panel.font = font
		panel.chosen.connect(_start_test)
		panel.closed.connect(func(): choosing_augment = false; _refresh())
		controls.add_child(panel)
		if normal_game != null:
			_button("返回普通牌局",Rect2(839,691,214,50),_leave_tests)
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
		_button("返回牌桌", Rect2(848,698,169,52), _cancel_win)
		var confirm := _button("按此牌型胡牌", Rect2(1033,698,225,52), func(): _confirm_win(picker.selected), true)
		picker.selection_changed.connect(func(available: bool): confirm.disabled = not available)
		return
	if rules_open:
		if fans_open:
			_add_fan_guide()
			_button("返回说明", Rect2(512, 732, 195, 45), _toggle_fans)
			_button("返回牌桌", Rect2(734, 732, 195, 45), _toggle_rules, true)
		else:
			_button("完整番表", Rect2(515, 643, 190, 48), _toggle_fans)
			_button("返回牌桌", Rect2(735, 643, 190, 48), _toggle_rules, true)
		return
	_button("主菜单",Rect2(1268,863,115,34),func(): get_tree().change_scene_to_file("res://menu.tscn"))
	_button("玩法说明", Rect2(1266, 24, 122, 41), _toggle_rules)
	_button("测试模式" if normal_game == null else "重选海克斯", Rect2(754,24,145,41), _show_tests)
	if game.phase == Round.Phase.FINISHED and not busy:
		if settlement == null:
			settlement = Settlement.new()
			settlement.game = game
			settlement.font = font
			settlement.heading = heading
			add_child(settlement)
			move_child(settlement, controls.get_index())
			settlement.completed.connect(_refresh)
		if settlement.payment_visible:
			_button("开始下一局", Rect2(1158,812,200,50), _continue_hand, true)
		elif settlement.finished():
			_button("下一步", Rect2(1158,812,200,50), func(): settlement.show_payment(); _refresh(), true)
		else:
			_button("跳过动画", Rect2(1158,812,200,50), settlement.finish)
		return
	var has_bench := game.has_card(0,Augments.Id.PANDORA)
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
		item_bar.position = Vector2(705, 855)
		item_bar.size = Vector2(540, 40)
		item_bar.used.connect(func(source, target): game.use_item(source, target); _refresh())
		controls.add_child(item_bar)
	if busy:
		return
	if game.phase == Round.Phase.STARGAZE and game.turn == 0:
		var order := Stargaze.new()
		order.tiles = game.wall_preview()
		order.wildcard = game.wildcard
		order.confirmed.connect(func(indices): game.confirm_stargaze(indices); _refresh())
		controls.add_child(order)
		return
	if tray.inline_active():
		tray.populate(controls,font)
		if game.phase == Round.Phase.REFORGE:
			_button("跳过",Rect2(1064,687,112,48),_apply_reforge.bind(true))
			_button("变形",Rect2(1190,687,192,48),_apply_reforge.bind(false),true).disabled = tray.staged.is_empty()
		elif game.phase == Round.Phase.CARRY:
			_button("跳过",Rect2(1064,687,112,48),_apply_carry.bind(true))
			_button("带入下一盘",Rect2(1190,687,192,48),_apply_carry.bind(false),true).disabled = tray.staged.size() != tray.selection_limit()
		else:
			_button("完成交换",Rect2(1190,687,192,48),_finish_exchange,true).disabled = game.needs_exchange_draw()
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
		if not choices.is_empty():
			actions.append(["听牌", _open_listen.bind(choices), false, []])
		if game.can_self_win():
			if game.listening(0):
				waiting_self_win = true
				var pickup := [game.drawn] if game.double_draws.is_empty() else game.double_draws
				actions.append(["跳过自摸",_play_listen_tiles.bind(pickup,false),false,[]])
			actions.append(["自摸胡牌", _request_win, true, []])
		for option in game.own_kongs():
			actions.append([ACTIONS[option.kind], _kong.bind(option), false, _option_tiles(option)])
	if not game.listening(0) and not game.double_draws.is_empty() and game.turn == 0 and game.phase == Round.Phase.DISCARD:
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
	var separate_single := game.drawn != game.wildcard or game.augment == Augments.Id.HEROIC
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
	if motion.kind() == Motion.Kind.DEAL or (motion.kind() == Motion.Kind.DRAW and game.turn == 0):
		return
	var right := _right_draws()
	var values := _hand_values(right)
	var right_count := right.size()
	if motion.kind() == Motion.Kind.MELD and game.turn == 0 and game.drawn >= 0:
		var draw_index := values.rfind(game.drawn)
		if draw_index >= 0:
			values.remove_at(draw_index)
		right_count = 0
	var locks := _hand_locks(values)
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
		if bench_target >= 0 or (game.phase == Round.Phase.CONVERT and motion.kind() == Motion.Kind.IDLE):
			b.playable = true
		b.disabled = not (b.playable or draggable)
		b.position = slot.position - Vector2(0, 7)
		b.size = slot.size + Vector2(0, 15)
		b.tooltip_text = Tiles.title(b.tile) + (" · 癞子" if b.is_wildcard else "")
		b.pressed.connect(_discard.bind(b))
		if draggable:
			tray.bind_tile(b,AugmentTray.Area.HAND,b.tile)
		elif game.has_card(0,Augments.Id.PANDORA):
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
		var b := _button("选牌" if i == bench_target else "＋",Rect2(41+i*66,765,58,81),_bench_click.bind(i))
		b.disabled = face < 0 and not can_store
		b.tooltip_text = "点击变为癞子，拖回手牌可取回" if game.phase == Round.Phase.CONVERT and game.turn == 0 and motion.kind() == Motion.Kind.IDLE and face >= 0 else "手牌可拖入或拖回，只有留在栏内的牌会变形。"
		if face >= 0:
			b.text = ""
			b.draw.connect(func():
				var rect := Rect2(3,3,52,70)
				Art.face(b,rect,face)
				if face == game.wildcard:
					Art.wildcard_corner(b,font,rect))
		if not b.disabled:
			tray.bind_tile(b,AugmentTray.Area.BENCH,face,i)

func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		pointer_on_table = make_input_local(event).position
		_update_hover()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		pointer_on_table = Vector2(-1, -1)
		_update_hover()

func _update_hover() -> void:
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
			draw_rect(Rect2(Vector2.ZERO, size), Color("#102b25"))
			_draw_rules_overlay()
		return
	draw_rect(Rect2(0, 0, 1440, 900), Color("#0c201e"))
	# Bamboo seal and masthead.
	Art.box(self, Rect2(49, 22, 42, 44), Color("#d2b77e"), 8)
	for i in range(3):
		var p := Vector2(61 + i * 8, 53 - i * 2)
		draw_line(p, p + Vector2(1, -20), Color("#214737"), 2, true)
		draw_line(p + Vector2(0, -9), p + Vector2(5, -14), Color("#214737"), 2, true)
	Art.label(self, heading, Vector2(108, 57), "竹间麻将", 34, CREAM)
	draw_line(Vector2(271, 32), Vector2(271, 57), Art.LINE, 1)
	Art.label(self, font, Vector2(294, 51), "四人牌桌" if normal_game == null else Augments.CARDS[game.augment].title, 18, Art.DIM)
	if game.wildcard >= 0:
		Art.face(self, Rect2(513, 14, 35, 48), game.wildcard)
		Art.label(self, font, Vector2(560, 50), "本局癞子 · " + Tiles.title(game.wildcard), 19, Art.GOLD)
	Art.label(self, font, Vector2(920, 51), "%s风圈 · 第 %02d 局     /     %s坐庄" % [Tiles.WINDS[game.round_wind()], game.number, SEATS[game.dealer]], 18, Art.GOLD, 318, HORIZONTAL_ALIGNMENT_RIGHT)
	felt.paint(self,font,game.wall.size(),game.dealer,-1 if game.phase == Round.Phase.FINISHED else game.turn)
	for seat in range(1,4):
		_draw_opponent(seat, Layout.SEAT_POS[seat])
	for seat in range(4):
		_draw_river(seat)
	if game.phase != Round.Phase.CARRY:
		_draw_melds(0)
	Art.label(self, font, Vector2(85, 622), game.last_play, 17, Color("#b0c8b8"))
	var human_turn := game.turn == 0 and game.phase == Round.Phase.DISCARD
	var status := "等待出牌"
	if motion.kind() == Motion.Kind.DEAL:
		status = "理牌中" if motion.elapsed >= Motion.SORT_START else "发牌中"
	elif motion.kind() == Motion.Kind.DRAW:
		status = "摸牌中"
	elif motion.kind() == Motion.Kind.DISCARD:
		status = "出牌中"
	elif motion.kind() == Motion.Kind.MELD:
		status = "亮牌中"
	elif game.phase == Round.Phase.FINISHED:
		status = "本局结束"
	elif game.phase == Round.Phase.EXCHANGE:
		status = Augments.CARDS[game.augment].title + " · 换牌中"
	elif game.phase == Round.Phase.STARGAZE:
		status = "观星 · 排列牌墙顶"
	elif game.phase == Round.Phase.CARRY:
		status = "路径依赖 · 留牌"
	elif game.phase == Round.Phase.CONVERT:
		status = "值得等待 · 选牌"
	elif game.phase == Round.Phase.REFORGE:
		status = "起手变形"
	elif not local_claims.is_empty():
		status = "请选择操作"
	elif game.listening(0):
		status = "已听牌 · 等待胡牌"
	elif human_turn:
		status = "请出牌"
	elif game.phase == Round.Phase.CLAIM:
		status = "等待应牌"
	Art.label(self, font, Vector2(1120, 622), status, 18, Art.GOLD, 234, HORIZONTAL_ALIGNMENT_RIGHT)
	Art.label(self, heading, Vector2(55, 725), "我的手牌", 30, CREAM)
	if game.has_card(0,Augments.Id.PANDORA):
		Art.label(self,font,Vector2(43,755),"备战席",15,Art.DIM)
	if game.augment == Augments.Id.LAST_DANCE and game.phase != Round.Phase.EXCHANGE:
		Art.label(self,font,Vector2(640,722),"已停摸 · 仍可应牌" if game.dance_finished else "最后一舞  %d / 8" % game.active_draws,17,Art.GOLD)
	if game.augment in [Augments.Id.SOLO, Augments.Id.GLUTTON]:
		Art.label(self,font,Vector2(640,722),"本局累计 +%d 番" % game.powers[0].bonus,17,Art.GOLD)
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
		Art.label(self,font,Vector2(420,722),"拖入最多七张，拖回手牌可撤选",18,Art.DIM)
	elif game.phase == Round.Phase.CARRY:
		Art.label(self,font,Vector2(420,722),"从手牌和副露中拖入五张，带到下一盘",18,Art.DIM)
	elif game.phase == Round.Phase.CONVERT:
		Art.label(self,font,Vector2(420,722),"点击手牌或备战席的牌变为癞子" if game.has_card(0,Augments.Id.PANDORA) else "点击一张手牌，变为本局癞子",18,Art.DIM)
	draw_line(Vector2(56, 871), Vector2(1384, 871), Color("#294139"), 1)
	if rules_open:
		_draw_rules_overlay()

func _draw_rules_overlay() -> void:
	if fans_open:
		draw_rect(Rect2(0, 0, 1440, 900), Color(0.02,0.06,0.05,0.84))
		Art.box(self, Rect2(286,91,868,713), Color("#14342c"), 18, Art.GOLD)
		Art.label(self, heading, Vector2(345,166), "国标 81 番", 38, CREAM)
	else:
		_draw_rules()

func _draw_opponent(seat: int, pos: Vector2) -> void:
	var active := seat == game.turn and game.phase != Round.Phase.FINISHED
	var text := "%s · %s   %d 花   %d 分" % [SEATS[seat], game.seat_name(seat), game.flowers[seat].size(), game.scores[seat]]
	Art.centered(self, font, Rect2(pos - Vector2(118,17), Vector2(236,34)), text, 19, Art.GOLD if active else CREAM)
	var n: int = game.hands[seat].size()
	var visible_count := n
	var flying_indices := []
	var faces: Array = game.hands[seat]
	if motion.kind() == Motion.Kind.DEAL:
		visible_count = 0
	elif seat == game.turn and game.drawn >= 0 and motion.kind() in [Motion.Kind.MELD, Motion.Kind.DRAW]:
		if motion.kind() == Motion.Kind.DRAW and not motion.queue[0].values.is_empty():
			faces = motion.queue[0].values
			n = faces.size()
			visible_count = n
			flying_indices = motion.queue[0].indices
		else:
			visible_count -= motion.queue[0].indices.size() if motion.kind() == Motion.Kind.DRAW else 1
	for i in range(visible_count):
		if flying_indices.has(i):
			continue
		if game.can_see_hand(0, seat):
			Art.face(self, Layout.revealed_slot(seat, i, n), faces[i])
		else:
			Art.back(self, Layout.back_slot(seat, i, n))
	_draw_melds(seat)

func _draw_melds(seat: int) -> void:
	var list: Array = game.melds[seat]
	for index in range(list.size()):
		if motion.kind() == Motion.Kind.MELD and motion.queue[0].seat == seat and motion.queue[0].index == index:
			continue
		var slot := Layout.meld_slot(seat, list, index)
		var meld: Dictionary = list[index]
		Art.meld_faces(self, slot.position, slot.size, meld.tiles, meld.kind == "concealed", hovered_face)

func _draw_river(seat: int) -> void:
	var river: Array = game.rivers[seat]
	for index in range(river.size()):
		if motion.kind() == Motion.Kind.DISCARD and seat == game.turn and index >= river.size() - (2 if not motion.queue[0].companion.is_empty() else 1):
			continue
		Art.public_face(self, Layout.river_slot(seat, index, river.size()), river[index], hovered_face)

func _draw_rules() -> void:
	draw_rect(Rect2(0,0,1440,900), Color(0.02,0.06,0.05,0.80))
	Art.box(self, Rect2(360, 149, 720, 570), Color("#14342c"), 18, Art.GOLD)
	Art.label(self, heading, Vector2(414, 227), "牌桌玩法", 39, CREAM)
	var lines := [
		["用牌", "144 张，含八张花。摸花亮出并从牌尾补牌。"],
		["癞子", "胡牌时可代任意牌，选定和法后按其番数结算。吃碰杠按原牌面。"],
		["出牌", "轮到你时自动摸牌，点击一张手牌打出。"],
		["应牌", "上家弃牌可吃，任意一家弃牌可碰、明杠或胡。"],
		["杠牌", "支持暗杠、明杠、补杠。杠后从牌尾补摸，可抢补杠。"],
		["胡牌", "普通和型、七对、十三幺、不靠和组合龙等，均须够番。"],
		["优先", "胡优先于碰、杠，再到吃。同优先级按出牌者下家起算。"],
		["番数", "玩家 1 番起和，人机总番至少 8 番。每张花另加 1 番。"],
		["圈风", "每四盘换圈，依次为东、南、西、北。"],
		["积分", "未和者各付底分 8。自摸三家另付番分，点胡由放铳者另付。"]
	]
	for i in range(lines.size()):
		var y := 263 + i * 39
		Art.label(self, font, Vector2(415,y), lines[i][0], 18, Art.GOLD)
		Art.label(self, font, Vector2(486,y), lines[i][1], 17, CREAM)

func _scroll_rows(rect: Rect2) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.position = rect.position
	scroll.size = rect.size
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	controls.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	scroll.add_child(rows)
	return rows

func _add_line(rows: Container, text: String, font_size: int, ink: Color) -> void:
	var line := Label.new()
	line.text = text
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_theme_font_override("font", font)
	line.add_theme_font_size_override("font_size", font_size)
	line.add_theme_color_override("font_color", ink)
	rows.add_child(line)

func _add_fan_guide() -> void:
	var rows := _scroll_rows(Rect2(345, 198, 756, 507))
	var last_value := -1
	for item in McrCalculator.catalog():
		if item.value != last_value:
			_add_line(rows, "%d 番" % item.value, 25, Art.GOLD)
			last_value = item.value
		_add_line(rows, "%s　%s" % [item.name, Guide.NOTES[item.name]], 18, CREAM)
