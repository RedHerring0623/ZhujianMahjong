extends SceneTree

# Repackage every official rule as a regular external pack with unrelated IDs.
# Compare real bot matches instead of testing a second implementation of each rule.
const Cards = preload("res://game/augments.gd")
const MatchState = preload("res://game/match_state.gd")
const ROOT := "user://augment-pack-parity"
var failures := 0
var aliases := {}

func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",what)

func _write(path: String, value: Variant) -> void:
	var file := FileAccess.open(ROOT+"/mirror/"+path,FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT+"/mirror/augments"))
	var manifest := {"id":"mirror","version":"1","api_version":1,"name":"规则对照","augments":[]}
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(Cards.Catalog.PATH))
	var definitions: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Cards.RULES))
	for row in rows:
		var id := int(row.id)
		var path := "augments/%s.json" % row.key
		manifest.augments.append(path)
		aliases[id] = Cards.Packs.numeric_id("mirror:"+row.key)
		row.id = row.key
		row.title = "对照%02d" % id
		row.icon = "ink:%d" % id
		row.effects = definitions[row.key]
		row.erase("key")
		_write(path,row)
	_write("mod.json",manifest)
	Cards.load_mods(ROOT)
	if not Cards.errors.is_empty() or Cards.CARDS.size()!=56:
		printerr("FAIL: external round-trip ",Cards.errors)
		quit(1)
		return
	for id in Cards.official_ids:
		var card: Dictionary = Cards.CARDS[aliases[id]]
		check(card.hooks==Cards.CARDS[id].hooks and card.traits==Cards.CARDS[id].traits,"same hooks %d" % id)
		for second in Cards.official_ids:
			check(Cards.can_add([id],second)==Cards.can_add([aliases[id]],aliases[second]),"same conflicts %d %d" % [id,second])
	# Each seat starts in hand four, carrying a legal triple. Play two hands so
	# carry, repeated triggers, the new dealer and end-of-match transitions run.
	for offset in range(0,28,4):
		var pools := []
		for seat in 4:
			var owned := [1+offset+seat]
			for i in range(1,28):
				var next := 1+(offset+seat+9*i)%28
				if Cards.can_add(owned,next):
					owned.append(next)
				if owned.size()==3:
					break
			check(owned.size()==3,"legal triple")
			pools.append(owned)
		var foreign := []
		for owned in pools:
			foreign.append(owned.map(func(id): return aliases[id]))
		for seed_value in [73,281]:
			var reference := _match(pools,seed_value+offset)
			var replay := _match(foreign,seed_value+offset)
			check(reference==replay,"equivalent complete games with IDs %s, seed %d" % [pools,seed_value])
	print("All 28 external copies, 784 ordered pairs and 28 paired hands: %d failures." % failures)
	quit(int(failures>0))

func _match(pools: Array, seed_value: int) -> Array:
	var state := MatchState.new()
	state.viewers = []
	var g := state.game
	g.rng.seed = seed_value
	g.number = 3
	for seat in 4:
		g.augment_pools[seat] = pools[seat].duplicate()
		g.powers[seat].augment = pools[seat][0]
	var hands := []
	var record_hand := func():
		var waits := []
		for seat in 4:
			for id in g.cards_for(seat):
				waits.append(g.item_wait(seat,id))
		hands.append([g.winner,g.winning_tile,g.winning_score.get("fan",0),g.scores,g.hands,g.melds,g.rivers,
			g.flowers,g.wall,g.rng.state,waits,g.powers.map(func(p): return [p.bonus,p.active_draws,p.locked_tiles,p.bench])].duplicate(true))
	g.hand_finished.connect(record_hand)
	state._start_hand()
	var result := state.run_bots([0,1,2,3])
	g.hand_finished.disconnect(record_hand)
	check(not result.has("error") and state.stage=="finished" and hands.size()==2,"all bots finished "+str(result))
	return hands
