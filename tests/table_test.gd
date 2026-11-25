extends SceneTree

const Round = preload("res://game/round.gd")
const Table = preload("res://table.tscn")
const HandTile = preload("res://ui/hand_tile.gd")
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
	var point := control.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, true)

func _button(caption: String) -> Button:
	for node in table.controls.get_children():
		if node is Button and node.text == caption:
			return node
	return null

func _run() -> void:
	table = Table.instantiate()
	root.add_child(table)
	await process_frame
	table.set_process(false)
	var g = table.game
	_click(_button("玩法说明"))
	_check(table.rules_open, "rules button opens rules")
	_click(_button("完整番表"))
	_check(table.fans_open and table.controls.find_children("*","Label",true,false).size() == 93, "81 entries plus 12 value headings")
	_click(_button("返回牌桌"))
	_check(not table.rules_open, "rules close")
	g.wildcard = 33
	g.drawn = 33
	g.hands = [[0,0,1,1,2,2,3,3,4,4,5,5,33,33], [], [], []]
	table._refresh()
	var tiles: Array = table.controls.get_children().filter(func(node): return node is HandTile)
	_check(tiles[0].tile == 33 and tiles[1].tile == 33 and tiles[0].is_wildcard and tiles[1].is_wildcard, "all jokers including the draw are marked at the left")
	_check(not tiles[2].is_wildcard and tiles[-1].tile == 5, "regular tiles follow jokers")
	g.drawn = 2
	table._refresh()
	tiles = table.controls.get_children().filter(func(node): return node is HandTile)
	_check(tiles[0].tile == 33 and tiles[-1].tile == 2, "non-joker draw stays separate")
	for button in table.controls.get_children():
		if button is HandTile:
			_click(button)
			break
	_check(g.hands[0].size() == 13 and g.rivers[0].size() == 1, "click a hand tile to discard")
	table._process(1)
	_check(g.phase != Round.Phase.CLAIM, "AI resolves opening discard")

	# The prior seat discards a tile that offers the player three different chows.
	g.hands = [[0,1,3,4,7,8,10,12,15,19,25,27,32],[],[],[2]]
	g.turn = 3
	g.phase = Round.Phase.DISCARD
	g.discard(2)
	table._refresh()
	_click(_button("吃 234"))
	_check(g.turn == 0 and g.melds[0].size() == 1 and g.melds[0][0].tiles == [1,2,3], "choose a specific chow")

	g.start_hand()
	g.turn = 2
	g.phase = Round.Phase.DISCARD
	g.hands = [[4,4,8,10,11,13,15,20,21,22,26,28,33],[],[4],[]]
	g.discard(4)
	table._refresh()
	_click(_button("碰"))
	_check(g.turn == 0 and not g.melds[0].is_empty() and g.melds[0][0].kind == "pung", "pung button")

	g.start_hand()
	g.turn = 0
	g.wildcard = 33
	g.drawn = 31
	g.hands[0] = [0,1,2,9,10,11,18,19,20,27,27,27,31,31]
	table._refresh()
	_click(_button("自摸胡牌"))
	var points: int = g.scores[0]
	_check(g.phase == Round.Phase.FINISHED and points == (8 + g.winning_score.fan) * 3, "self-win from table")
	var old_number: int = g.number
	_click(_button("开始下一局"))
	_check(g.number == old_number+1 and g.hands[g.dealer].size() == 14 and g.scores[0] == points, "restart and carry score")
	print("Table mouse-input checks: %d failures." % failures)
	quit(1 if failures else 0)
