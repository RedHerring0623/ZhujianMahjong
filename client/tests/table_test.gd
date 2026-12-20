extends SceneTree

const Round = preload("res://game/round.gd")
const Table = preload("res://table.tscn")
const HandTile = preload("res://ui/hand_tile.gd")
const Motion = preload("res://ui/table_motion.gd")
const Layout = preload("res://ui/table_layout.gd")
var table
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ", message)
		failures += 1

func _click(control: Control) -> void:
	if control == null:
		_check(false, "expected a visible control")
		return
	_click_point(control.get_global_rect().get_center())

func _click_point(point: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)

func _hover(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	root.push_input(event, true)

func _button(caption: String) -> Button:
	for node in (table.book if table.fans_open else table.controls).get_children():
		if node is Button and node.text == caption:
			return node
	return null

func _test_river_layout() -> void:
	for seat in range(4):
		var columns := 12 if seat in [0,2] else 8
		var bottom := [588, 600, 294, 600]
		for count in [14, columns * 3, columns * 3 + 1, columns * 5]:
			var last := Layout.river_slot(seat, count - 1, count)
			_check(last.end.y + 3 <= bottom[seat], "river stays clear of melds, winds and footer")
			if count == 14:
				_check(last.size == Vector2(32,40), "normal midgame keeps the larger face")
			for i in range(columns, count):
				var prev := Layout.river_slot(seat, i - columns, count)
				var slot := Layout.river_slot(seat, i, count)
				_check(prev.end.y + 3 <= slot.position.y, "next row clears the tile base")

func _run() -> void:
	_test_river_layout()
	table = Table.instantiate()
	table.store = table.Store.new(":memory:")
	root.add_child(table)
	await process_frame
	table.set_process(false)
	var g = table.game
	_check(table.motion.kind() == Motion.Kind.DEAL and table.motion.queue[0].tiles.size() == 13, "deal before the dealer draw")
	var deal: Dictionary = table.motion.queue[0]
	var sorted := deal.tiles.duplicate() as Array
	for i in range(13):
		sorted[deal.slots[i]] = deal.tiles[i]
	var expected: Array = table._ordered_hand(0)
	expected.erase(g.drawn)
	_check(sorted == expected, "each dealt copy lands in its sorted position")
	_click(_button("玩法说明"))
	_check(table.rules_open, "rules button opens rules")
	var paused_at: float = table.motion.elapsed
	table._process(1)
	_check(table.motion.elapsed == paused_at and not table.motion.visible, "rules pause current flight")
	_click(_button("完整番表"))
	_check(table.fans_open and table.book.matches.size()==81, "full illustrated list")
	_click(_button("返回牌桌"))
	_check(not table.rules_open, "rules close")
	table._process(2)
	_check(table.motion.kind() == Motion.Kind.DRAW, "dealer flips the fourteenth tile after sorting")
	table._process(1)
	g.wildcard = 33
	g.drawn = 33
	g.hands = [[0,0,1,1,2,2,3,3,4,4,5,5,33,33], [], [], []]
	table._refresh()
	var tiles: Array = table.controls.get_children().filter(func(node): return node is HandTile)
	_check(tiles[0].tile == 33 and tiles[1].tile == 33 and tiles[0].is_wildcard and tiles[1].is_wildcard, "all jokers including the draw are marked at the left")
	_check(not tiles[2].is_wildcard and tiles[-1].tile == 5, "regular tiles follow jokers")
	_hover(tiles[0].get_global_rect().get_center())
	_check(table.hovered_face == 33, "hover matches the printed joker face")
	_hover(tiles[2].get_global_rect().get_center())
	_check(table.hovered_face == 0, "move directly to another face")
	table._refresh()
	await process_frame
	_check(table.hovered_face == 0, "stationary pointer keeps its match after rebuilding the hand")
	_hover(Vector2(70,675))
	_check(table.hovered_face == -1, "leaving the hand clears the highlight")
	g.drawn = 2
	table._refresh()
	tiles = table.controls.get_children().filter(func(node): return node is HandTile)
	_check(tiles[0].tile == 33 and tiles[-1].tile == 2, "non-joker draw stays separate")
	for button in table.controls.get_children():
		if button is HandTile:
			_click(button)
			break
	_check(g.hands[0].size() == 13 and g.rivers[0].size() == 1, "click a hand tile to discard")
	_check(table.motion.kind() == Motion.Kind.DISCARD and not table.motion.marker.has_area(), "discard flies before marker")
	table._process(1)
	_check(table.motion.marker == Layout.river_slot(0,0,1), "rim marks landed discard")
	_check(table.controls.is_greater_than(table.motion.marker_layer), "table popups draw above the discard marker")
	table._process(1)
	_check(g.phase != Round.Phase.CLAIM, "AI resolves opening discard")
	table._process(1)

	# The prior seat discards a tile that offers the player three different chows.
	g.hands = [[0,1,3,4,7,8,10,12,15,19,25,27,32],[],[],[2]]
	g.turn = 3
	g.phase = Round.Phase.DISCARD
	table._play_discard(2, Layout.back_slot(3,0,1))
	_check(not table.motion.queue[0].from_player and _button("吃 234") == null, "opponent throw precedes claims")
	table._process(1)
	table._refresh()
	_check(_button("吃 234").get_child_count() == 1 and table._option_tiles({"kind":"chow","first":1}) == [1,2,3], "specific chow faces on the button")
	_click(_button("吃 234"))
	_check(g.turn == 0 and g.melds[0].size() == 1 and g.melds[0][0].tiles == [1,2,3], "choose a specific chow")
	_check(table.motion.kind() == Motion.Kind.MELD and table.motion.queue[0].tiles == [1,2,3] and not table.motion.marker.has_area(), "claimed group shown and marker cleared")
	table._process(1)

	g.start_hand()
	table.motion.reset()
	g.turn = 2
	g.phase = Round.Phase.DISCARD
	g.hands = [[4,4,8,10,11,13,15,20,21,22,26,28,33],[],[4],[]]
	g.discard(4)
	table._refresh()
	_click(_button("碰"))
	_check(g.turn == 0 and not g.melds[0].is_empty() and g.melds[0][0].kind == "pung", "pung button")
	table._process(1)

	# Upgrade that pung, then flip a wildcard supplement into the left side.
	g.hands[0].append(4)
	g.drawn = 4
	g.wall = [33, 30]
	g.wildcard = 33
	table._refresh()
	_click(_button("补杠"))
	_check(g.rob_kong and table.motion.kind() == Motion.Kind.IDLE, "upgrade waits for rob-kong choices")
	table._process(1)
	_check(table.motion.kind() == Motion.Kind.MELD and table.motion.queue[0].tiles == [4,4,4,4], "completed upgrade displays four tiles")
	table._process(1)
	_check(table.motion.kind() == Motion.Kind.DRAW and table.motion.queue[0].values[table.motion.queue[0].indices[0]] == 33 and table.motion.queue[0].right_count == 0, "supplement flip targets wildcard block")
	table._process(1)

	g.start_hand()
	table.motion.reset()
	g.turn = 0
	g.wildcard = 33
	g.opening_draw = false
	g.flowers[0] = []
	g.drawn = 30
	g.hands[0] = [0,0,0,3,3,3,10,10,10,25,25,25,30,30]
	table._refresh()
	_click(_button("自摸胡牌"))
	var catalog := preload("res://ui/fan_cinematic.gd").SCENES
	var paintings := {}
	for row in McrCalculator.catalog():
		_check(preload("res://ui/limit_opening.gd").FILMS.has(row.name) == (int(row.value) == 88), "limit opening follows the base value of " + str(row.name))
		if int(row.value) >= 12:
			_check(catalog.has(row.name), "missing high fan art for " + str(row.name))
	for name_text in catalog:
		var index: int = catalog[name_text][0]
		_check(index >= 0 and index < 45 and not paintings.has(index), "distinct art for " + name_text)
		paintings[index] = true
	var points: int = g.scores[0]
	_check(g.phase == Round.Phase.FINISHED and points == (8 + g.winning_score.fan) * 3, "self-win from table")
	_check(table.store.profile().points == points and table.store.profile().matches == 1, "standard win credited before the animation")
	var result = table.settlement
	_check(g.winning_tile == 30 and result._hand_groups()[0].size() == 13, "one self-drawn tile displayed separately")
	_check(result.intro.visible and not result.fan_scroll.visible and _button("开始下一局") == null, "win sweep opens before the fan list")
	table._process(result.first_fan + 0.1)
	_check(not result.intro.visible and result.fan_scroll.visible and result.elapsed < result.total_at, "fans appear before the total")
	var previous: int = result.amounts[result.names[0]]
	for name_text in result.names:
		var amount: int = result.amounts[name_text]
		_check(amount <= previous, "fan reveal in descending subtotal order")
		previous = amount
	var pung: int = result.names.find("碰碰和")
	var four: int = result.names.find("四暗刻")
	_check(four >= 0 and pung > four, "four concealed pungs plays before all pungs")
	_check(g.winning_score.included.get("碰碰和") == 6 and not g.winning_score.details.has("碰碰和"), "absorbed six fan are display-only")
	table._process(result.fan_starts[four] + 0.4 - result.elapsed)
	_check(result.feature.visible and result.feature.key == "四暗刻" and result.active_fan == four, "four concealed pungs opens its own illustration")
	table._process(result.fan_starts[pung] + 0.4 - result.elapsed)
	_check(result.pop.visible and result.active_fan == pung, "only the all-pungs card is presented")
	_click(_button("玩法说明"))
	var elapsed: float = result.elapsed
	table._process(5)
	_click(_button("返回牌桌"))
	_check(result.elapsed == elapsed, "rules pause and resume the settlement")
	table._process(result.total_at - result.elapsed + 0.1)
	_check(not result.payment_visible, "total revealed before seat payments")
	table._process(2)
	_check(result.finished() and not result.pop.visible and _button("开始下一局") == null, "finished fan breakdown waits for the player")
	_click(_button("下一步"))
	_check(result.payment_visible and not result.fan_scroll.visible, "next opens the separate payment page")
	_check(result.account_text.contains("player") and table.store.profile().matches == 1,"payment page displays the single receipt")
	var old_number: int = g.number
	_click(_button("开始下一局"))
	_check(g.number == old_number+1 and g.hands[g.dealer].size() == 14 and g.scores[0] == points, "restart and carry score")
	# East seat in the East round, with three open groups, waits on 9 bamboo.
	table.motion.reset()
	g.number = 1
	g.dealer = 0
	g.turn = 3
	g.wildcard = 33
	g.hands = [[9,10,11,26], [], [], [26]]
	g.melds[0] = [{"kind":"pung","tiles":[27,27,27]}, {"kind":"chow","tiles":[21,22,23]}, {"kind":"pung","tiles":[7,7,7]}]
	g.flowers[0] = [34,35,36,37]
	table._play_discard(26, Layout.back_slot(3,0,1))
	table._process(1)
	table._process(1)
	_check(g.phase == Round.Phase.CLAIM, "wait for the player's five-fan discard win")
	var waiting_tiles: Array = table.controls.get_children().filter(func(node): return node is HandTile)
	_hover(waiting_tiles[-1].get_global_rect().get_center())
	_check(waiting_tiles[-1].disabled and table.hovered_face == 26, "hover still works while waiting for a claim")
	_click(_button("胡牌"))
	_check(g.winner == 0 and g.winning_score.get("fan",0) == 9, "five fan plus four flowers on 9 bamboo")
	_check(table.store.profile().points == points + 33 and table.store.profile().matches == 2,"second hand only credits its own delta")
	_check(g.winning_tile == 26 and table.settlement._hand_groups()[0] == [9,10,11,26], "claimed tile split from hand and melds")
	_click(_button("跳过动画"))
	_check(table.settlement.finished() and _button("开始下一局") == null, "skip stops on the fan breakdown")
	_click(_button("下一步"))
	_check(_button("开始下一局") != null, "manual next unlocks continuation")
	await _test_win_picker(false)
	await _test_win_picker(true)
	g.start_hand()
	table.motion.reset()
	g.wall = []
	g._draw(1)
	table._refresh()
	table._process(1)
	_check(table.settlement.finished() and table.settlement.names.is_empty() and g.opening_scores == g.scores, "drawn hand reveals unchanged scores")
	_check(table.store.records(1)[0].net == 0 and table.store.profile().points == g.scores[0],"standard draw saved with zero change")
	_test_account()
	_test_listen_controls()
	_test_pair_listen_preview()
	print("Table mouse-input checks: %d failures." % failures)
	table.free()
	# Allow the dummy mixer to release the last settlement recording.
	await create_timer(0.25).timeout
	quit(1 if failures else 0)

func _test_account() -> void:
	var account: Dictionary = table.store.profile()
	var previous_id: String = table.hand_id
	table._start_test(Round.Augments.Id.ONES)
	table.motion.reset()
	table.game.wall.clear()
	table.game._draw(0)
	table._refresh()
	_check(table.settlement.account_text.contains("测试模式") and table.store.profile() == account,"a trial draw does not affect the account")
	table._leave_tests()
	_check(table.hand_id == previous_id and table.store.profile() == account,"restoring a finished table does not settle twice")
	var store = table.store
	table.store = table.Store.new("user://missing-"+table.Store.new_id()+"/test.sqlite3")
	table._new_hand()
	table.motion.reset()
	table.game.wall.clear()
	table.game._draw(1)
	table._refresh()
	table._process(1)
	_click(_button("下一步"))
	_check(_button("开始下一局") == null and _button("测试模式").disabled,"unwritten hand cannot be silently lost")
	table.store = store
	_click(_button("重试保存"))
	_check(_button("开始下一局") != null and store.profile().matches == account.matches+1,"retry records exactly one hand")

func _test_listen_controls() -> void:
	var g: Round = table.game
	g.start_hand()
	table.motion.reset()
	var base := [1,2,9,10,11,18,19,20,27,27,27,31,31]
	g.hands[0] = base + [28]
	g.turn = 0
	g.phase = Round.Phase.DISCARD
	g.drawn = 28
	g.wildcard = 33
	g.wall = [30,0,29]
	table._refresh()
	_click(_button("听牌"))
	var picker = table.controls.get_child(-1)
	var target: HandTile = picker.buttons.back()
	_check(target.tile == 28 and target.listen_candidate,"legal discard is highlighted in hand")
	_hover(target.get_global_rect().get_center())
	_check(picker.preview.has(0) and picker.preview.has(3) and picker.preview.has(33),"hover shows both natural waits and the joker")
	_check(not picker.preview.has(28),"non-winning face is excluded")
	_click(target)
	_check(g.listening(0) and g.rivers[0].back() == 28 and table.motion.kind() == Motion.Kind.DISCARD,"declaring from the picker animates the selected tile")
	table.motion.reset()
	g._draw(0)
	table._refresh()
	table._process(2)
	table._process(2)
	_check(g.hands[0] == base and g.rivers[0].back() == 29,"local nonwinning draw automatically discards after animation")
	table.motion.reset()
	g._draw(0)
	table._refresh()
	table._process(2)
	table._process(2)
	_check(_button("自摸胡牌") != null and _button("跳过自摸") != null and g.drawn == 0,"winning draw stops automatic play")
	_click(_button("跳过自摸"))
	_check(g.phase == Round.Phase.CLAIM and g.listening(0) and g.rivers[0].back() == 0,"skip resumes automatic play")

func _test_pair_listen_preview() -> void:
	var g: Round = table.game
	g.start_hand()
	table.motion.reset()
	g.turn = 0
	g.phase = Round.Phase.DISCARD
	g.wildcard = 33
	g.hands[0] = [1,2,9,10,11,18,19,20,27,27,27,31,31,28,28]
	g.drawn = 28
	g.double_draws = [28,28]
	g.rivers = [[0,0,0,0],[],[],[]]
	g.hands[1] = [3,3,3,3]
	g.melds[2] = [{"kind":"pung","tiles":[33,33,33]}]
	table._refresh()
	_click(_button("听牌"))
	var picker = table.controls.get_child(-1)
	var a: HandTile = picker.buttons[-2]
	var b: HandTile = picker.buttons[-1]
	_hover(a.get_global_rect().get_center())
	_check(a.listen_candidate and b.listen_candidate and not picker.preview.is_empty(),"both actual copies can start the pair")
	_click(a)
	_check(a.listen_selected and b.listen_candidate and not g.listening(0),"first physical tile selected without discarding")
	_hover(b.get_global_rect().get_center())
	_check(picker.preview.has(0) and picker.remaining[0]==0 and picker.remaining[3]==4 and picker.remaining[33]==1,"exact pair preview counts exhausted, private and public faces")
	_check(not str(picker.preview[3]).is_empty(),"wait displays an example scoring pattern")
	_click(a)
	_check(picker.first == -1,"clicking the selected tile resets the first choice")
	_click(picker.find_children("*","Button",false,false)[-1])
	_check(not g.listening(0) and g.hands[0].size()==15 and _button("听牌").visible,"cancel restores the original hand")
	_click(_button("听牌"))
	picker = table.controls.get_child(-1)
	_click(picker.buttons[-2])
	_click(picker.buttons[-1])
	_check(g.listening(0) and g.hands[0].size()==13 and g.rivers[0].slice(-2)==[28,28],"two distinct identical tiles declare a legal double discard")

func _test_win_picker(self_draw: bool) -> void:
	var g = table.game
	g.start_hand()
	table.motion.reset()
	g.wildcard = 33
	g.opening_draw = false
	g.flowers[0] = [34]
	g.hands = [[0,0,1,1,2,2,3,3,4,4,5,5,6], [], [], [33]]
	g.turn = 0 if self_draw else 3
	if self_draw:
		g.hands[0].append(33)
		g.drawn = 33
	else:
		g.discard(33)
	table._refresh()
	var caption := "自摸胡牌" if self_draw else "胡牌"
	var before: Array = g.scores.duplicate()
	_click(_button(caption))
	table._process(2)
	_check(g.winner == -1 and g.scores == before and table.win_options.size() > 1, "wait for wildcard selection")
	_click(_button("返回牌桌"))
	_check(_button(caption) != null and g.scores == before, "cancel preserves win opportunity")
	_click(_button(caption))
	var picker = table.controls.get_child(0)
	var top: int = table.win_options[0].fan
	picker._filter("没有这个番种")
	_check(_button("按此牌型胡牌").disabled, "empty filter cannot settle")
	picker._filter("清一色")
	_check(not _button("按此牌型胡牌").disabled and picker.selected > 0, "filter selects a matching division")
	await process_frame
	var second: Rect2 = picker.list.get_item_rect(1)
	_click_point(picker.list.global_position + second.get_center())
	_check(picker.selected == picker.visible_indices[1], "click another matching division")
	var chosen: Dictionary = table.win_options[picker.selected]
	var fan: int = chosen.fan
	_check(fan < top and chosen.details.has("清一色") and chosen.win_as == 6, "same joker completes a lower regular form")
	_click(_button("按此牌型胡牌"))
	_check(g.winner == 0 and g.winning_score == chosen, "settle the exact selected division")
	var shown := []
	for group in table.settlement._hand_groups():
		shown.append_array(group)
	shown.sort()
	var standing: Array = g.hands[0].duplicate()
	standing.erase(33)
	standing.sort()
	_check(g.winning_tile == 33 and shown == standing, "selected joker win shows the physical winning tile exactly once")
	var delta: int = 3 * (8 + fan) if self_draw else 24 + fan
	_check(g.scores[0] - before[0] == delta, "selected fan determines payment")
