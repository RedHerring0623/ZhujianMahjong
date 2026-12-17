extends SceneTree

# Repackage every official rule as a regular external pack with unrelated IDs.
# Compare real bot matches instead of testing a second implementation of each rule.
const Cards = preload("res://game/augments.gd")
const MatchState = preload("res://game/match_state.gd")
const ROOT := "user://augment-pack-parity"
var failures := 0
var aliases := {}

# A mid-match redraft must draw from the same universe as the owned triple.
# The mixed test process registers both catalogs, unlike either actual game.
class ParityMatch extends MatchState:
	var deck := []
	func _catalog() -> Array:
		return deck

func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",what)

func _write(path: String, value: Variant) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()

func _load_copies() -> void:
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(Cards.Catalog.PATH))
	var definitions: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Cards.RULES))
	# Use the actual pack size limit. Separate runs with different catalog sizes
	# so an old extra manifest cannot introduce duplicate cards after a rollback.
	# Group names are pack-scoped. Never split a family at the 32-card boundary.
	var groups := {}
	for row in rows:
		var key: String = row.get("group",":"+row.key)
		if not groups.has(key):
			groups[key] = []
		groups[key].append(row)
	var batches := [[]]
	for group in groups.values():
		if batches.back().size()+group.size()>Cards.Packs.MAX_PACK_CARDS:
			batches.append([])
		batches.back().append_array(group)
	var directory := ROOT+"/%d-%d" % [rows.size(),batches.size()]
	for index in batches.size():
		var pack := "mirror_%d" % index
		var folder := directory+"/"+pack+"/"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder+"augments"))
		var manifest := {"id":pack,"version":"1","api_version":Cards.Packs.API,"name":"规则对照","augments":[]}
		for row in batches[index]:
			var id := int(row.id)
			var path := "augments/%s.json" % row.key
			manifest.augments.append(path)
			aliases[id] = Cards.Packs.numeric_id(pack+":"+row.key)
			row.id = row.key
			row.title = "对照%02d" % id
			# A custom project illustration is not a PNG bundled with the pack.
			if not Cards.Catalog.valid_ink(row.icon):
				row.icon = "ink:1"
			row.effects = definitions[row.key]
			row.erase("key")
			_write(folder+path,row)
		_write(folder+"mod.json",manifest)
	Cards.load_mods(directory)

func _initialize() -> void:
	_load_copies()
	var ids := Cards.official_ids.duplicate()
	ids.sort()
	var count := ids.size()
	if not Cards.errors.is_empty() or count == 0 or aliases.size()!=count or Cards.CARDS.size()!=2*count:
		printerr("FAIL: external round-trip ",Cards.errors)
		quit(1)
		return
	for id in ids:
		var card: Dictionary = Cards.CARDS[aliases[id]]
		check(card.hooks==Cards.CARDS[id].hooks and card.traits==Cards.CARDS[id].traits,"same hooks %d" % id)
		for second in ids:
			check(Cards.can_add([id],second)==Cards.can_add([aliases[id]],aliases[second]),"same conflicts %d %d" % [id,second])
	# Each seat starts in hand four, carrying a legal triple. Wrap the last
	# group to cover a catalog whose size is not a multiple of four.
	var paired_hands := 0
	for offset in range(0,count,4):
		var pools := []
		for seat in 4:
			var first := offset+seat
			var owned := [ids[first%count]]
			for i in count:
				var next: int = ids[(first+9+i)%count]
				if Cards.can_add(owned,next):
					owned.append(next)
				if owned.size()==3:
					break
			check(owned.size()==3,"legal triple starting at %s" % owned[0])
			pools.append(owned)
		var foreign := []
		for owned in pools:
			foreign.append(owned.map(func(id): return aliases[id]))
		for seed_value in [73,281]:
			var reference := _match(pools,seed_value+offset)
			var replay := _match(foreign,seed_value+offset)
			check(reference==replay,"equivalent complete games with IDs %s, seed %d" % [pools,seed_value])
			paired_hands += reference.size()
	print("All %d external copies, %d ordered pairs and %d paired hands: %d failures." % [count,count*count,paired_hands,failures])
	quit(int(failures>0))

func _match(pools: Array, seed_value: int) -> Array:
	var state := ParityMatch.new()
	var external: bool = not Cards.official_ids.has(pools[0][0])
	state.deck = Cards.official_ids.map(func(id): return aliases[id]) if external else Cards.official_ids.duplicate()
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
		var chosen := []
		for seat in 4:
			for id in g.cards_for(seat):
				waits.append(g.item_wait(seat,id))
				chosen.append(state.deck.find(id))
		hands.append([g.winner,g.winning_tile,g.winning_score.get("fan",0),g.scores,g.hands,g.melds,g.rivers,
			g.flowers,g.wall,g.rng.state,chosen,waits,g.powers.map(func(p): return [p.bonus,p.active_draws,p.locked_tiles,p.bench])].duplicate(true))
	g.hand_finished.connect(record_hand)
	state._start_hand()
	var result := state.run_bots([0,1,2,3])
	g.hand_finished.disconnect(record_hand)
	check(not result.has("error") and state.stage=="finished" and hands.size()==2,"all bots finished "+str(result))
	return hands
