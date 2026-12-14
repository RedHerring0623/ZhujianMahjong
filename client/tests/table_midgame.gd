extends SceneTree
const Table = preload("res://table.tscn")
const Round = preload("res://game/round.gd")
const Motion = preload("res://ui/table_motion.gd")
const HandTile = preload("res://ui/hand_tile.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var table = Table.instantiate()
	table.store = table.Store.new(":memory:")
	root.add_child(table)
	var g: Round = table.game
	var pung_example := OS.get_cmdline_user_args().has("--pung")
	g.rng.seed = 22 if pung_example else 219
	g.number = 0
	table._new_hand()
	# Build a legal midgame from the same wall, declining all opening claims.
	for i in range(48 if pung_example else 56):
		if not g.discard(g.drawn):
			quit(1)
			return
		g.resolve({})
	table.motion.reset()
	table._refresh()
	if not OS.get_cmdline_user_args().has("--replay"):
		return
	Engine.max_fps = 30
	table.set_process(false)
	var thrown := []
	var hold := 0
	var saw_pung := false
	for frame in range(510):
		if frame == 20:
			var tile = table.controls.get_children().filter(func(c): return c is HandTile).back()
			table._discard(tile)
		if table.motion.kind() == Motion.Kind.IDLE and g.phase == Round.Phase.CLAIM and not table.local_claims.is_empty():
			table._resolve({})
		if table.motion.kind() == Motion.Kind.DISCARD and table.motion.elapsed == 0:
			thrown.append(g.turn)
			print("Discard: ", g.turn, " / ", g.offered)
		if table.motion.kind() == Motion.Kind.MELD and table.motion.queue[0].meld_kind == "pung" and table.motion.queue[0].has("claim"):
			var event: Dictionary = table.motion.queue[0]
			saw_pung = saw_pung or (event.claim.seat == 1 and event.seat == 2)
		table._process(1.0 / 30.0)
		await process_frame
		if frame > 20 and g.turn == 0 and g.phase == Round.Phase.DISCARD and table.motion.kind() == Motion.Kind.IDLE:
			hold += 1
			if hold == 25:
				print("Returned to hand: ", g.drawn, " seats: ", thrown)
				quit(0 if thrown == [0,1,2,3] and g.drawn >= 0 and (not pung_example or saw_pung) else 1)
				return
	quit(1)
