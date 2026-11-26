extends SceneTree

const Round = preload("res://game/round.gd")
const Augments = preload("res://game/augments.gd")
const Motion = preload("res://ui/table_motion.gd")
const PanelScript = preload("res://ui/augment_panel.gd")
const HandTile = preload("res://ui/hand_tile.gd")
const Layout = preload("res://ui/table_layout.gd")
var failures := 0
var table

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",description)

func _run() -> void:
	_dragons()
	_reforge()
	_dance()
	_pandora()
	await _table_flow()
	print("Augment rules, animation and input checks: %d failures." % failures)
	quit(1 if failures else 0)

func _dragons() -> void:
	var g := Round.new()
	g.augment = Augments.Id.DRAGONS
	g.rng.seed = 36
	g.start_hand()
	var all := g.wall.duplicate()
	for seat in range(4):
		all.append_array(g.hands[seat])
		all.append_array(g.flowers[seat])
	for face in [31,32,33,g.wildcard]:
		check(g.hands[0].has(face),"gift in opening hand")
		all.erase(face)
	check(all.size()==144 and g.hands[0].size()==14,"four external tiles replace four wall draws")
	for face in range(34):
		check(all.count(face)==4,"wall keeps its original copies")
	g.hands[0] = [31,31,31,31,31,0,1,2,10,11,12,22,22,22]
	g.wildcard = 31
	g.drawn = 0
	check(g.can_self_win(),"fifth physical wildcard can stand for a legal face")

func _reforge() -> void:
	var g := Round.new()
	g.augment = Augments.Id.REFORGE
	g.rng.seed = 5
	g.start_hand()
	var before: Array = g.hands[0].duplicate()
	var records := []
	g.augment_triggered.connect(func(_id, _caption, old, result): records.append([old,result]))
	check(g.phase==Round.Phase.REFORGE and before.size()==13,"before first dealer draw")
	check(not g.reforge(before.slice(0,8)) and not g.reforge([83]) and g.hands[0]==before,"reject bad selection atomically")
	check(g.reforge(before.slice(0,7)) and g.hands[0].size()==14 and not g.reforge([]),"one use, exact hand size")
	for i in range(7):
		check(records[0][0][i]!=records[0][1][i],"each chosen face changes")
	g.start_hand()
	check(g.reforge([]) and g.turn==1 and g.hands[0].size()==13,"nondealer may pass before dealer draws")

func _dance() -> void:
	var g := Round.new()
	g.augment = Augments.Id.LAST_DANCE
	g.wildcard = 33
	g.wall.assign(range(34))
	g.hands[0] = [0,1,2,9,10,11,18,19,20,27,27,27,31]
	for i in range(7):
		g._draw(0)
		check(g.active_draws==i+1 and g.phase==Round.Phase.DISCARD,"normal draws one through seven")
		g.discard(g.drawn)
	g._draw(0,true)
	check(g.active_draws==7,"kong supplement excluded")
	g.discard(g.drawn)
	g.wall.assign([12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31,32])
	g._draw(0)
	check(g.phase==Round.Phase.EXCHANGE and g.exchange_pool.size()==20 and g.hands[0].size()==13,"20 real options replace the eighth draw")
	check(not g.dance_pick(30) and not g.finish_dance(),"must choose a real tile")
	check(g.dance_pick(g.exchange_pool.find(32)) and g.hands[0].size()==14,"choose one draw")
	check(g.dance_pick(g.exchange_pool.find(31),g.hands[0].find(32)) and g.exchange_pool.size()==19,"equal exchange")
	check(g.finish_dance() and g.wall.size()==20 and g.can_self_win(),"finish once, return unused tiles, allow self win")
	check(g.self_win() and g.winner==0,"exchange wins by self draw")
	g._draw(0)
	check(g.turn==1,"pass future active draws to next seat")
	g.phase = Round.Phase.DISCARD
	g.hands = [[0,1,2,9,10,11,18,19,20,27,27,27,31],[],[],[31]]
	g.turn=3
	g.discard(31)
	check(g.claims(0).has({"kind":"win"}),"still allowed to win from a discard")
	g.resolve({0:{"kind":"win"}})
	check(g.winner==0,"passive win settles")
	g.phase=Round.Phase.DISCARD
	g.dance_can_self_draw=false
	g.turn=3
	g.hands=[[0,0,0,9,10,11,18,19,20,27,27,27,31],[],[],[0]]
	g.wall=[31,34,17]
	g.discard(0)
	g.resolve({0:{"kind":"kong"}})
	check(g.turn==0 and g.drawn==31 and g.phase==Round.Phase.DISCARD,"passive exposed kong still takes a supplement")
	check(not g.can_self_win() and not g.self_win() and g.own_kongs().is_empty(),"after the dance only opponents' tiles may win or form kongs")
	g.start_hand()
	g.active_draws=7
	g.wall=[34,12]
	g._draw(0)
	check(g.exchange_pool==[12] and g.flowers[0].has(34),"short wall with flowers")
	check(g.dance_pick(0) and g.finish_dance() and g.wall.is_empty(),"short-wall pool finishes")

func _pandora() -> void:
	var g := Round.new()
	g.augment=Augments.Id.PANDORA
	g.phase=Round.Phase.DISCARD
	g.hands[0]=[1,2,2,3]
	check(g.set_bench(0,2) and g.set_bench(1,2) and not g.set_bench(2,3),"two slots with duplicate faces")
	check(not g.set_bench(1,8) and g.hands[0].size()==4,"bench stores physical hand copies")
	g.turn=3
	g.hands[3]=[2]
	g.wall=[14,15,16]
	g.discard(2)
	g.resolve({0:{"kind":"pung"}})
	check(g.melds[0].size()==1 and g.bench==[-1,-1],"both benched tiles consumed by pung")
	g.set_bench(1,1)
	g._draw(0,true)
	check(g.bench==[-1,1],"no reroll on supplement")
	g._draw(0)
	check(g.bench[1]!=1 and g.hands[0].has(g.bench[1]),"reroll before normal draw")
	var kept: int = g.bench[1]
	check(g.set_bench(1,-1) and g.hands[0].has(kept),"return to hand without loss")
	g.hands[0]=[2,2,2,2]
	g.set_bench(0,2)
	g.set_bench(1,2)
	check(g.declare_kong({"kind":"concealed","tile":2}) and g.bench==[-1,-1],"benched tiles form concealed kong")
	g.hands=[[1,2,9,10,11,18,19,20,27,27,27,31,31],[],[],[0]]
	g.melds=[[],[],[],[]]
	g.wall=[8,9]
	g.set_bench(0,1)
	g.set_bench(1,2)
	g.turn=3
	g.discard(0)
	check(g.claims(0).has({"kind":"win"}) and g.claims(0).has({"kind":"chow","first":0}),"reserved sequence counts toward chow and ron")
	g.resolve({0:{"kind":"chow","first":0}})
	check(g.bench==[-1,-1] and g.melds[0][0].tiles==[0,1,2],"chow consumes both reserve slots")

func _button(parent: Node, caption: String) -> Button:
	for b in parent.get_children():
		if b is Button and b.text==caption:
			return b
	return null

func _mouse(at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position=at
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=down
	root.push_input(e,true)

func _click(node: Control) -> void:
	if node==null:
		check(false,"expected clickable control")
		return
	var at:=node.get_global_rect().get_center()
	_mouse(at,true)
	_mouse(at,false)

func _panel():
	for c in table.controls.get_children():
		if c is PanelScript:
			return c
	return null

func _drag(source: Vector2, target: Vector2) -> void:
	_mouse(source,true)
	var previous := source
	for at: Vector2 in [source + (target-source).normalized()*24, target]:
		var move := InputEventMouseMotion.new()
		move.position = at
		move.relative = at - previous
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(move,true)
		previous = at
		await process_frame
	_mouse(target,false)
	await process_frame

func _hand_buttons() -> Array:
	return table.controls.get_children().filter(func(n): return n is HandTile)

func _hand_point(index: int) -> Vector2:
	return _hand_buttons()[index].get_global_rect().get_center()

func _table_flow() -> void:
	table=preload("res://table.tscn").instantiate()
	root.add_child(table)
	await process_frame
	table.set_process(false)
	var normal=table.game
	for id in [Augments.Id.DRAGONS,Augments.Id.REFORGE,Augments.Id.PANDORA,Augments.Id.LAST_DANCE]:
		_click(_button(table.controls,"测试模式" if table.normal_game==null else "重选海克斯"))
		var picker=_panel()
		check(picker!=null,"test selector opens")
		_click(_button(picker,Augments.NAMES[id]))
		check(table.game.augment==id,"start selected test")
		match id:
			Augments.Id.DRAGONS:
				table._process(3)
				check(table.motion.kind()==Motion.Kind.AUGMENT and table.motion.queue[0].after.size()==4,"dragon reveal after deal")
			Augments.Id.REFORGE:
				table._process(3)
				check(_panel()==null and _hand_buttons().size()==13,"reforge on ordinary table with actual hand")
				for i in range(7):
					await _drag(_hand_point(0), Layout.augment_slot(i,7).get_center())
				await _drag(_hand_point(0), Layout.augment_slot(0,7).get_center())
				check(table.tray.staged.size()==7 and _hand_buttons().size()==6,"stage seven and reject eighth")
				await _drag(Layout.augment_slot(0,7).get_center(), _hand_point(0))
				check(table.tray.staged.size()==6 and _hand_buttons().size()==7,"unstage directly into hand")
				_click(_button(table.controls,"变形"))
				check(table.motion.kind()==Motion.Kind.AUGMENT and table.motion.queue[0].before.size()==6,"reforge exactly staged tiles")
			Augments.Id.PANDORA:
				table._process(3)
				table._process(3)
				var original: Array = table.game.hands[0].duplicate()
				await _drag(_hand_point(0),Vector2(70,799))
				await _drag(_hand_point(0),Vector2(137,799))
				check(not table.game.bench.has(-1),"fill both bench slots")
				await _drag(Vector2(70,799),Vector2(720,610))
				check(not table.game.bench.has(-1),"cancel off-table drop preserves bench")
				await _drag(Vector2(70,799),_hand_point(0))
				check(table.game.bench.count(-1)==1 and table.bench_target==-1,"return one to visible hand by dragging")
				await _drag(Vector2(137,799),Vector2(1360,815))
				check(table.game.bench==[-1,-1] and table.game.hands[0]==original,"return second into blank end of hand")
				await _drag(_hand_point(0),Vector2(137,799))
				table.game._draw(0)
				check(table.motion.kind()==Motion.Kind.AUGMENT and table.motion.queue[0].after.size()==1,"only occupied bench slot rerolls")
				table._refresh()
				table._process(3)
				table._process(3)
				var after_draw: Array = table.game.hands[0].duplicate()
				await _drag(Vector2(137,799),_hand_point(0))
				check(table.game.bench==[-1,-1] and table.game.hands[0]==after_draw and table.game.rivers[0].is_empty(),"return on own turn does not discard")
			Augments.Id.LAST_DANCE:
				table.motion.reset()
				table.game.active_draws=7
				table.game._draw(0)
				table._refresh()
				check(table.motion.kind()==Motion.Kind.AUGMENT and table.motion.queue[0].after.size()==20,"dance fan reveal")
				table._process(3)
				check(_panel()==null and _button(table.controls,"完成交换").disabled,"exchange at reveal position on table")
				var pos := Layout.augment_slot(0,20).get_center()
				_mouse(pos,true)
				_mouse(pos,false)
				check(table.game.drawn==-1,"clicking pool does not draw or swap")
				await _drag(pos,Vector2(1350,805))
				check(table.game.exchange_pool.size()==19 and _hand_buttons().size()==14,"drag first draw into hand strip")
				for from_hand in [false,true]:
					var pool_pos := Layout.augment_slot(0,19).get_center()
					var outgoing: int = _hand_buttons()[-1].tile
					var incoming: int = table.game.exchange_pool[0]
					var pool: Array = table.game.exchange_pool.duplicate()
					var hand: Array = table.game.hands[0].duplicate()
					pool.erase(incoming)
					pool.append(outgoing)
					pool.sort()
					hand.erase(outgoing)
					hand.append(incoming)
					hand.sort()
					if from_hand:
						await _drag(_hand_point(-1),pool_pos)
					else:
						await _drag(pool_pos,_hand_point(-1))
					var actual_pool: Array = table.game.exchange_pool.duplicate()
					actual_pool.sort()
					check(table.game.hands[0]==hand and actual_pool==pool,"one-for-one swap in either direction")
					var display: Array = _hand_buttons().map(func(b): return b.tile)
					check(display==table._ordered_hand(0),"hand sorted immediately, jokers first")
					var ordered_pool: Array = table.game.exchange_pool.duplicate()
					ordered_pool.sort_custom(func(a,b): return (-1 if a==table.game.wildcard else a) < (-1 if b==table.game.wildcard else b))
					check(table.game.exchange_pool==ordered_pool,"exchange pool sorted after every swap")
				_click(_button(table.controls,"完成交换"))
				check(table.game.dance_finished and table.motion.kind()==Motion.Kind.AUGMENT,"exchange UI returns to table")
				table._process(3)
				check(table._hand_values()==table._ordered_hand(0),"confirmed exchange preserves sorted hand")
	_click(_button(table.controls,"重选海克斯"))
	_click(_button(table.controls,"返回普通牌局"))
	check(table.game==normal and table.game.augment==Augments.Id.NONE,"normal game resumes")
