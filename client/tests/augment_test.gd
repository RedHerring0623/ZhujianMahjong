extends SceneTree

const Round = preload("res://game/round.gd")
const Augments = preload("res://game/augments.gd")
const Motion = preload("res://ui/table_motion.gd")
const PanelScript = preload("res://ui/augment_panel.gd")
const HandTile = preload("res://ui/hand_tile.gd")
const Stargaze = preload("res://ui/stargaze.gd")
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
	_artwork()
	_opening_gifts()
	_grab_bag()
	_carry()
	_suit_locks()
	_bonuses()
	_first_pung()
	_claim_effects()
	_check_tray_layout()
	_stargaze()
	_guided_draw()
	_oracle()
	_growth_and_replacements()
	_items()
	_double_draw()
	await _table_flow()
	await _new_card_controls()
	print("Augment rules, animation and input checks: %d failures." % failures)
	quit(1 if failures else 0)

func _artwork() -> void:
	var panel := PanelScript.new()
	panel.font = SystemFont.new()
	panel.font.font_names = PackedStringArray(["Microsoft YaHei UI","PingFang SC","Noto Sans CJK SC"])
	root.add_child(panel)
	var seen := []
	while true:
		for choice in panel.get_children():
			if not choice is PanelScript.Choice:
				continue
			var id: int = choice.card_id
			seen.append(id)
			check(PanelScript.Choice.Illustrations.icon(id) != null,"draft illustration exists for %d" % id)
			check(choice.accessibility_description == Augments.rule(id),"card description matches its saved ID")
			var bounds := PanelScript.Choice.RULE_BOUNDS
			var text_size := panel.font.get_multiline_string_size(choice.rule_text,HORIZONTAL_ALIGNMENT_LEFT,bounds.size.x,choice.rule_size,-1,PanelScript.Art.WRAP)
			check(text_size.y <= bounds.size.y,"rule fits %s" % Augments.CARDS[id].title)
		if (panel.page+1)*PanelScript.PAGE_SIZE >= Augments.CARDS.size():
			break
		panel._change_page(1)
	check(seen == Augments.CARDS.keys(),"test gallery covers all cards in display order")
	panel.search.text = "18番"
	panel.search.text_changed.emit(panel.search.text)
	check(panel.page==0 and panel.search.results().has(Augments.Id.SOARING_DRAGON),"search rules without spaces")
	panel.search.text = "#59"
	panel.search.text_changed.emit(panel.search.text)
	check(panel.faces.size()==1 and panel.faces[0].card_id==Augments.Id.LIGHT_BRIDGE,"exact ID search")
	panel.free()
	panel = PanelScript.new()
	panel.online = true
	panel.local_draft = true
	panel.font = SystemFont.new()
	panel.offers = [1,5,8]
	root.add_child(panel)
	check(panel.search==null and panel.tiers.is_empty() and panel.faces.map(func(c): return c.card_id)==panel.offers,"no trial filters or extra offers during a draft")
	panel.free()
	var motion := Motion.new()
	for name in ["备战席","潘朵拉的备战席"]:
		motion.show_augment(Augments.Id.PANDORA,"左家 · "+name+" · 轮转",[],[])
		check(motion.queue.back().caption == "左家 · 潘朵拉的备战席 · 轮转","expand the bench title only once")
	motion.marker_layer.free()
	motion.free()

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

func _oracle() -> void:
	var g := Round.new()
	g.rng.seed = 6
	g.augment = Augments.Id.ORACLE
	g.start_hand()
	var plain := g.recommended_discards(0)
	g.powers[1].augment = Augments.Id.GUIDED_DRAW
	var rng_before := g.rng.state
	var wall_before := g.wall.duplicate()
	var gloves := g.recommended_discards(0)
	check(plain != gloves and not gloves.is_empty(),"guided opponent changes forecast on the same sampled hidden deals")
	check(g.rng.state == rng_before and g.wall == wall_before,"oracle leaves RNG and wall untouched")
	g.wall.reverse()
	g.hands[1].fill(28)
	g._oracle_state.clear()
	check(g.recommended_discards(0) == gloves,"hidden faces and actual wall order cannot influence recomputation")
	g.powers[1].augment = Augments.Id.NONE
	g.wildcard = 33
	g.hands[0] = [0,1,2,9,26]
	g.melds[0] = [{"kind":"chow","tiles":[12,13,14]},{"kind":"chow","tiles":[18,19,20]},{"kind":"pung","tiles":[27,27,27]}]
	g.rivers[2] = [9,9,9]
	g.hands[1] = [10,11,3,4,5,6,7,8,21,21,21,29,29]
	check(g.recommended_discards(0) == [9],"discard dead singleton to wait on the live face")
	g.powers[1].augment = Augments.Id.OPEN_HAND
	check(g.recommended_discards(0) == [26],"avoid the visible opponent's guaranteed ron on one dot")
	check(g.bot_discard()==26 and g.recommended_discards(1).is_empty(),"only holder sees and follows the oracle")
	g.discard(9)
	check(g.recommended_discards(0).is_empty(),"player may ignore the suggestion and badges expire after discard")

func _guided_draw() -> void:
	var g := Round.new()
	g.wildcard = 32
	g.powers[2].augment = Augments.Id.GUIDED_DRAW
	g.hands[2] = [0,1,2,9,10,11,18,19,20,27,27,27,31]
	g.wall = [35,31,34]
	g._draw(2)
	check(g.drawn==31 and g.wall.is_empty() and g.flowers[2]==[34,35],"guided draw follows the full flower chain")
	check(g.last_guided_pool==3 and g.can_self_win(),"last tile is exclusively a self-draw")
	g = Round.new()
	g.augment = Augments.Id.GUIDED_DRAW
	g.wildcard = 32
	g.hands[0] = [0,1,2,9,10,11,18,19,20,27,27,27,31]
	g.wall = [12,31]
	g._draw(0,true)
	check(g.drawn==12 and g.active_draws==0 and g.last_guided_pool==-1,"kong supplement bypasses guidance")
	g.wall = [34,35]
	g._draw(0)
	check(g.phase==Round.Phase.FINISHED and g.flowers[0]==[35,34],"flowers exhaust the wall")
	g = Round.new()
	g.augment = Augments.Id.GUIDED_DRAW
	g.wildcard = 33
	g.hands[0] = [0,0,1,4,7,9,12,15,18,21,24,27,30]
	g.wall = [28]
	g._draw(0)
	check(g.last_guided_pool==6 and g.drawn==28 and g.wall.is_empty(),"no reachable shape falls back to the physical draw")
	var picked := {}
	for seed_value in range(12):
		g = Round.new()
		g.augment = Augments.Id.GUIDED_DRAW
		g.guided_hold_percent = 0
		g.rng.seed = seed_value
		g.start_hand()
		picked[g.last_guided_pool] = true
		var all := g.wall.duplicate()
		for who in range(4):
			all.append_array(g.hands[who])
			all.append_array(g.flowers[who])
		check(all.size()==144 and all.count(g.drawn)==4,"guided dealer draw conserves the physical tile")
	check(picked.has(0) and picked.has(2),"fan and set pools reachable on opening draws")
	var open_chows := Round.Tiles.counts([0,1,2,9,10,11,18,19,20])
	var pair_pool := McrCalculator.guided_pools(Round.Tiles.counts([0,1,4,31]),
		Round.Tiles.counts([2,4,29,31]),open_chows,33,3,true)
	check((pair_pool[4]&7)==1,"pair of fives leaves a live one-two wait opposite fixed chows")
	# Compare every live face with the real scorer, including knitted shapes,
	# duplicate orphans, seven pairs, and both held and drawn jokers.
	for hand in [[0,8,9,17,18,26,27,28,29,30,31,32,33],
			[0,3,6,10,13,16,20,23,26,27,28,29,30],
			[0,3,6,10,13,16,20,23,26,31,31,31,27],
			[0,0,1,1,2,2,3,3,4,4,5,5,6],[0,1,2,9,10,11,18,19,20,27,27,32,31]]:
		var counts := Round.Tiles.counts(hand)
		var stock := PackedInt32Array()
		var fixed := PackedInt32Array()
		fixed.resize(34)
		for n in counts:
			stock.append(4-n)
		var pools := McrCalculator.guided_pools(counts,stock,fixed,32,0,false)
		for tile in range(34):
			var score := Round.Scoring.evaluate(hand+[tile],[],32,tile,Round.Scoring.SELF_DRAW)
			check(((pools[tile]&7)==3)==not score.is_empty(),"guided winning face %s + %d" % [hand,tile])

func _growth_and_replacements() -> void:
	var g := Round.new()
	g.augment = Augments.Id.GROWTH
	g.hands[0] = [27, 28, 8]
	g.wall = [29, 35, 3, 4, 34]
	g._draw(0)
	check(g.drawn == 29 and g.flowers[0] == [34], "growth keeps flowers and draws dominant honors")
	g.wall = [1, 3]
	for i in range(3):
		g._draw(0)
		check(g.drawn >= 27 and g.drawn < 34 and g.wall == [1, 3], "growth in depleted category")
	g._draw(0)
	check(g.drawn == 3, "growth stops after four active draws")
	for card in Augments.REPLACED_SUITS:
		g.augment = card
		var suit: int = Augments.REPLACED_SUITS[card]
		g.start_hand()
		for face: int in g.hands[0]:
			check(face / 9 != suit, "opening replacement")
		g.wildcard = 32
		g.wall = [34, suit * 9]
		g._draw(0, true)
		check(g.drawn / 9 != suit and g.drawn != 32 and g.wall.is_empty(), "kong and flower replacement")

func _items() -> void:
	var originals := {Augments.Id.FORGE:["wildcard",8], Augments.Id.COPY:["copy",6], Augments.Id.CHEF:["suit",4]}
	for card in Augments.ITEMS:
		var item := Augments.trait_for(card,"item")
		var wait_count: int = item.cooldown
		if originals.has(card):
			check([item.kind,wait_count] == originals[card],"original item kind and cooldown")
		# This fixture exercises repeatable cooldowns. Resources, conditions and
		# usage limits have dedicated fixtures in the state and century tests.
		if item.has("cost") or item.has("mode_cost") or item.has("if") or item.has("limit"):
			continue
		var g := Round.new()
		g.augment = card
		g.wildcard = 32
		g.hands[0] = [3, 3, 9, 32]
		g.rivers[0] = [18]
		g.drawn = 3
		g.phase = Round.Phase.DISCARD
		var target: int = {"shift":1,"echo":-1,"wildcard":-1}.get(item.kind,2)
		var activate := func(index: int) -> bool:
			if item.kind=="choice":
				return Round.Decisions.act(g,0,"item",0,0,[index],card)
			return g.use_item(index,target)
		check(not activate.call(-1), "item rejects bad source")
		if item.kind == "copy":
			check(not g.use_item(1, 1) and not g.use_item(1, 3) and not g.use_item(3, 1), "copy rejects same slot and either joker")
		check(activate.call(1), "charged item accepted")
		check(g.hands[0].size() == 4 and g.hands[0].has(g.drawn), "item preserves draw and hand size")
		match item.kind:
			"copy": check(g.drawn == 9, "copy target")
			"wildcard": check(g.drawn == 32, "forge target")
			"suit": check(g.drawn / 9 == 2 and g.drawn != 32, "spatula suit")
			"shift": check(g.drawn == 4, "rank shift")
			"resuit": check(g.drawn == 21, "same rank in another suit")
			"echo": check(g.drawn == 18, "echo last discard")
		check(not activate.call(0), "no immediate reuse")
		for i in range(wait_count):
			g.phase = Round.Phase.DISCARD
			check(g.item_wait(0,card) == wait_count-i and not activate.call(0), "item stays locked until its last required discard")
			g.hands[0].append(4)
			check(g.discard(4), "recharge on own discard")
		g.phase = Round.Phase.DISCARD
		check(activate.call(0), "item recharge duration")
		g.start_hand()
		check(g.powers[0].item_wait == 0, "items start ready each hand")

func _reforge() -> void:
	var g := Round.new()
	g.augment = Augments.Id.REFORGE
	g.rng.seed = 5
	g.start_hand()
	var before: Array = g.hands[0].duplicate()
	var records := []
	g.augment_triggered.connect(func(_seat, _id, _caption, old, result): records.append([old,result]))
	check(g.phase==Round.Phase.REFORGE and before.size()==13,"before first dealer draw")
	check(not g.reforge(before.slice(0,8)) and not g.reforge([83]) and g.hands[0]==before,"reject bad selection atomically")
	check(g.reforge(before.slice(0,7)) and g.hands[0].size()==14 and not g.reforge([]),"one use, exact hand size")
	for i in range(7):
		check(records[0][0][i]!=records[0][1][i],"each chosen face changes")
	g.start_hand()
	check(g.reforge([]) and g.turn==1 and g.hands[0].size()==13,"nondealer may pass before dealer draws")

	for card in [Augments.Id.SWAP_CHARACTERS,Augments.Id.SWAP_DOTS,Augments.Id.SWAP_BAMBOO]:
		var combo := Round.new()
		combo.augment_pools[1] = [Augments.Id.REFORGE,card]
		combo.rng.seed = 5
		combo.start_hand()
		var hand: Array = combo.hands[1].duplicate()
		var events := []
		combo.augment_triggered.connect(func(seat,id,_caption,old,result):
			if seat == 1:
				events.append([id,old,result]))
		var selected := hand.slice(0,7)
		check(combo.reforge(selected), "reforge with a suit replacement")
		check(events.size() == 2 and events[0][0] == Augments.Id.REFORGE and events[1][0] == card, "reforge plays before the matching suit replacement")
		if events.size() != 2:
			continue
		for face in selected:
			hand.erase(face)
		hand.append_array(events[0][2])
		for face in events[1][1]:
			hand.erase(face)
			check(face / 9 == Augments.REPLACED_SUITS[card], "only the matching suit triggers")
		for face in events[1][2]:
			check(face != combo.wildcard, "replacement excludes the wildcard")
		hand.append_array(events[1][2])
		hand.sort()
		check(combo.hands[1] == hand, "final hand matches both animations")
		for face in hand:
			check(face / 9 != Augments.REPLACED_SUITS[card], "no matching suit after reforge")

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
	check(not g.exchange_pick(30) and not g.finish_exchange(),"must choose a real tile")
	check(g.exchange_pick(g.exchange_pool.find(32)) and g.hands[0].size()==14,"choose one draw")
	check(g.exchange_pick(g.exchange_pool.find(31),g.hands[0].find(32)) and g.exchange_pool.size()==19,"equal exchange")
	check(g.finish_exchange() and g.wall.size()==20 and g.can_self_win(),"finish once, return unused tiles, allow self win")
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
	check(g.exchange_pick(0) and g.finish_exchange() and g.wall.is_empty(),"short-wall pool finishes")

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

func _opening_gifts() -> void:
	for id in [Augments.Id.ONES, Augments.Id.QUICK_START, Augments.Id.CHARACTERS, Augments.Id.DOTS, Augments.Id.BAMBOO]:
		var g := Round.new()
		g.augment = id
		g.rng.seed = 106
		var gifts := []
		g.augment_triggered.connect(func(_seat, _id, _caption, _old, tiles): gifts.assign(tiles))
		for dealer in range(2):
			g.start_hand()
			if id == Augments.Id.ONES:
				check(gifts == [0, 9, 18], "opening ones in all three suits")
			elif id == Augments.Id.QUICK_START:
				check(gifts.size() == 3 and gifts.count(gifts[0]) == 3 and g.melds[0].is_empty(), "concealed opening triplet")
			else:
				check(gifts.size() == 5 and g.locked_tiles == gifts, "lock exactly five opening copies")
				for tile: int in gifts:
					check(tile / 9 == Augments.SUITS[id], "opening suit")
			var physical := g.wall.duplicate()
			for seat in range(4):
				physical.append_array(g.hands[seat])
				physical.append_array(g.flowers[seat])
			for face in gifts:
				physical.erase(face)
			for face in range(42):
				check(physical.count(face) == (4 if face < 34 else 1), "generated tiles are external")
			check(g.hands[0].size() == (14 if dealer == 0 else 13), "gifts replace opening draws")

func _grab_bag() -> void:
	var g := Round.new()
	g.augment = Augments.Id.GRAB_BAG
	g.start_hand()
	check(g.exchange_pool.size() == 5 and g.exchange_pool.filter(func(f): return f >= 27).size() == 2, "bag generates three numbered tiles and two honors")
	check(g.phase == Round.Phase.EXCHANGE and not g.exchange_pick(0), "bag requires a matching outgoing tile")
	var wall := g.wall.duplicate()
	var pool := g.exchange_pool.duplicate()
	var hand: Array = g.hands[0].duplicate()
	var incoming: int = pool.pop_front()
	pool.append(hand.pop_front())
	hand.append(incoming)
	hand.sort()
	check(g.exchange_pick(0, 0) and g.hands[0] == hand and g.wall == wall and g.drawn < 0, "bag exchange preserves hand size and wall order")
	var after := g.exchange_pool.duplicate()
	pool.sort()
	after.sort()
	check(pool == after and g.finish_exchange() and not g.finish_exchange(), "bag can confirm only once")
	check(g.exchange_pool.is_empty() and g.active_draws == 1 and not g.dance_finished and g.hands[0].size() == 14, "dealer draws normally after bag")
	var pickup: int = wall.pop_back()
	while pickup >= 34:
		pickup = wall.pop_front()
	check(g.drawn == pickup and g.wall == wall, "unused exchange pool never enters wall")

func _carry() -> void:
	var g := Round.new()
	g.augment = Augments.Id.PATH
	g.start_hand()
	check(not g.begin_carry(), "cannot inherit during an active hand")
	g.hands[0] = [1, 1]
	g.melds[0] = [{"kind":"pung", "tiles":[3, 3, 3]}]
	g.wall.clear()
	g._draw(0)
	check(g.begin_carry() and not g.confirm_carry([1,1,1,3,3]) and not g.confirm_carry([1]), "validate inheritance multiplicity and length")
	var selected := [1, 1, 3, 3, 3]
	check(g.confirm_carry(selected) and g.hands[0].count(1) >= 2 and g.hands[0].count(3) >= 3, "concealed and exposed copies carried into next opening")
	check(g.number == 2 and g.hands[0].size() == 13 and g.melds[0].is_empty() and g.carry_pool.is_empty(), "new hand clears carry selection and rotates dealer")
	g.wall.clear()
	g._draw(0)
	check(g.begin_carry() and g.confirm_carry([]) and g.number == 3, "inheritance can be skipped")

func _suit_locks() -> void:
	var g := Round.new()
	g.augment = Augments.Id.CHARACTERS
	g.hands = [[0,0,1,1,2,3,4,8],[],[],[1]]
	g.locked_tiles = [0,1,1,2,3]
	g.phase = Round.Phase.DISCARD
	check(not g.discard(1) and not g.discard(0,-1,true), "locked copies cannot be discarded normally")
	check(g.discard(0) and g.locked_tiles.count(0) == 1, "unlocked copy of same face is playable")
	g.phase = Round.Phase.DISCARD
	g.turn = 3
	g.wall = [20,21]
	g.discard(1)
	g.resolve({0:{"kind":"pung"}})
	check(g.locked_tiles == [0,2,3] and g.discard(2) and not g.meld_discard, "locked copies form pung and one locked discard is permitted")
	g._draw(0)
	check(not g.discard(3), "next draw restores discard restriction")
	g.hands[0] = [0,0,0,0,3]
	g.locked_tiles = [0,0,3]
	check(g.declare_kong({"kind":"concealed","tile":0}) and g.discard(3) and g.locked_tiles.is_empty(), "kong supplement preserves permission for one discard")

func _bonuses() -> void:
	var g := Round.new()
	g.phase = Round.Phase.DISCARD
	g.wildcard = 33
	g.wall.resize(20)
	g.flowers[0] = [34]
	g.hands[0] = [0,1,2,9,10,11,18,19,20,31,33]
	g.melds[0] = [{"kind":"concealed","tiles":[3,3,3,3]}]
	g.drawn = 33
	var base := g._score(0)
	g.augment = Augments.Id.ASCENSION
	check(g._score(0).fan == base.fan, "ascension excludes exactly twenty")
	g.wall.pop_back()
	var options := g.wildcard_win_options(0)
	check(not options.is_empty() and options[0].details["飞升 ×2"] * 2 == options[0].fan, "each ascension option includes its own bonus")
	check(g.self_win(0) and g.winning_score.fan == base.fan * 2 and g.scores[0] == (8 + 2 * base.fan) * 3, "ascension doubles flowers and fan, then applies base payment")
	g.phase = Round.Phase.DISCARD
	g.augment = Augments.Id.CHARACTERS
	var suit := g._score(0)
	check(suit.fan == base.fan + 7 and suit.details[Augments.CARDS[g.augment].title] == 7, "count printed suit in concealed tiles and all four kong tiles")
	g.hands[1] = g.hands[0].duplicate()
	g.melds[1] = g.melds[0].duplicate(true)
	check(not g._score(1).details.has(Augments.CARDS[g.augment].title), "opponents do not receive player bonus")
	g.hands[0].erase(2)
	g.turn = 3
	g.hands[3] = [2]
	g.discard(2)
	g.resolve({0:{"kind":"win"}})
	check(g.winner == 0 and g.winning_score.details[Augments.CARDS[g.augment].title] == 7, "discard win counts claimed tile exactly once")

func _first_pung() -> void:
	var g := Round.new()
	g.augment = Augments.Id.WORTH_WAITING
	g.phase = Round.Phase.DISCARD
	g.hands = [[0,0,1,1,8],[],[],[0,1]]
	g.turn = 3
	g.wall = [19]
	g.wildcard = 32
	g.discard(0)
	g.resolve({0:{"kind":"pung"}})
	check(g.phase == Round.Phase.CONVERT and not g.discard(8) and not g.convert_to_wildcard(9), "first pung waits for a held tile")
	check(g.convert_to_wildcard(8) and g.hands[0] == [1,1,32] and g.wall == [19], "chosen tile becomes current wildcard")
	check(not g.convert_to_wildcard(1) and g.discard(32), "conversion is followed by normal discard")
	g.phase = Round.Phase.DISCARD
	g.turn = 3
	g.discard(1)
	g.resolve({0:{"kind":"pung"}})
	check(g.phase == Round.Phase.DISCARD, "second pung cannot convert")
	g.start_hand()
	check(not g.converted_after_pung, "first pung resets next hand")

func _claim_effects() -> void:
	var g := Round.new()
	g.augment = Augments.Id.TRICK_BAG
	g.rng.seed = 92
	g.start_hand()
	check(g.hands[0].has(g.wildcard), "trick bag includes a starting wildcard")
	for kind in ["chow", "pung", "kong"]:
		g.wall = [5,6]
		g.turn = 0
		g.phase = Round.Phase.DISCARD
		g.wildcard = 33
		g.hands = [[4,8], [2,3,4,4,4], [], []]
		g.melds = [[],[],[],[]]
		g.powers[1].augment = Augments.Id.GLUTTON
		g.discard(4)
		var claim := {"kind":"chow","first":2} if kind == "chow" else {"kind":kind}
		g.resolve({1:claim})
		check(g.hands[0] == [33] and g.powers[1].bonus == 5, "bag triggers for each meld and glutton only for chow")
		if kind == "chow":
			g.hands[1] = [9,10,11,18,19,20,27,27,27,31,31]
			g.drawn = 31
			check(g.self_win() and g.winning_score.details.get("暴食") == 5, "claimed five adds five fan in settlement")
	g.start_hand()
	check(g.powers[1].bonus == 0, "earned chow bonus resets each hand")
	g.augment = Augments.Id.SOLO
	g.turn = 0
	g.phase = Round.Phase.DISCARD
	g.hands = [[4,16],[4,4],[],[]]
	check(not g.discard(0) and g.powers[0].bonus == 0, "failed discard cannot earn fan")
	g.discard(4)
	g.resolve({1:{"kind":"pung"}})
	check(g.powers[0].bonus == 10 and g.rivers[0].is_empty(), "claimed discard still counts exactly once")
	g.hands[0] = [1,2,9,10,11,18,19,20,27,27,27,31,31]
	g.hands[1] = [0]
	g.discard(0)
	check(g.claims(0).is_empty(), "solo declines all outside wins and melds")
	g.resolve({0:{"kind":"win"}})
	check(g.winner < 0, "solo cannot claim a forged discard win")
	g.turn = 0
	g.phase = Round.Phase.DISCARD
	g.hands[0].append(3)
	g.drawn = 3
	check(g.self_win() and g.winning_score.details.get("独自升级") == 10, "solo self draw adds named bonus")
	g.phase = Round.Phase.DISCARD
	g.hands[0] = [4,4,4,4]
	g.wall = [3,2]
	check(g.declare_kong({"kind":"concealed","tile":4}), "solo may declare concealed kong")

func _check_tray_layout() -> void:
	for count in range(1,21):
		var panel := Layout.augment_tray(count)
		check(panel.position.x>=300 and panel.end.x<=1140,"exchange panel leaves room for side seats")
		for i in range(count):
			var slot := Layout.augment_slot(i,count)
			check(panel.encloses(slot.grow(10)),"raised exchange tile stays inside the panel")
			for j in range(i):
				check(not slot.grow(3).intersects(Layout.augment_slot(j,count).grow(3)),"each exchange tile can be picked")

func _stargaze() -> void:
	var g := Round.new()
	g.augment = Augments.Id.STARGAZE
	g.start_hand()
	check(g.phase == Round.Phase.STARGAZE and g.hands[0].size() == 13 and g.opening_draw, "dealer previews before opening draw")
	g.wall = [22,23,1,2,1,34,4]
	var original := g.wall.duplicate()
	check(g.wall_preview() == [4,34,1,2,1] and not g.confirm_stargaze([0,1,2,3,3]) and g.wall == original, "preview is top first and invalid reorder is atomic")
	check(g.confirm_stargaze([1,0,4,2,3]) and g.drawn == 22 and g.flowers[0].has(34), "moving a flower first draws replacement from tail")
	check(g.wall == [23,2,1,1,4] and g.active_draws == 1 and g.opening_draw and not g.confirm_stargaze([]), "remaining order and opening turn survive confirmation")
	g._draw(0,true)
	check(g.drawn == 23 and g.active_draws == 1 and g.phase == Round.Phase.DISCARD, "supplement bypasses stargaze")
	g.wall = [1,2]
	g._draw(0)
	check(g.wall_preview() == [2,1] and g.confirm_stargaze([1,0]) and g.drawn == 1, "short-wall preview")
	g._draw(0)
	check(g.drawn == 2 and g.phase == Round.Phase.DISCARD, "single remaining tile draws directly")

func _double_draw() -> void:
	var waiting := [1,2,9,10,11,18,19,20,27,27,27,31,31]
	for chosen in [0,3]:
		var g := Round.new()
		g.augment = Augments.Id.HEROIC
		g.wildcard = 33
		g.hands[0] = waiting.duplicate()
		g.wall = [22,3,0]
		g._draw(0)
		check(g.double_draws == [0,3] and g.hands[0].size() == 15 and g.active_draws == 1 and g.can_self_win(), "one turn includes both independent winning draws")
		var options := g.wildcard_win_options(0)
		var selected := options.map(func(o): return o.winning_face).find(chosen)
		check(selected >= 0 and g.self_win(selected) and g.winning_tile == chosen and g.hands[0].size() == 14 and g.winning_score.fan == options[selected].fan, "selected actual tile and fan reach settlement")
	var g := Round.new()
	g.augment = Augments.Id.HEROIC
	g.wildcard = 33
	g.hands = [waiting.duplicate(),[0,0],waiting.duplicate(),[]]
	g.wall = [22,3,0]
	g._draw(0)
	var before: Array = g.hands[0].duplicate()
	check(not g.discard(0) and not g.discard_pair([0,0]) and g.hands[0] == before and g.rivers[0].is_empty(), "two distinct physical tiles submitted atomically")
	check(g.discard_pair([0,3]) and g.rivers[0] == [0,3], "both discards enter the same claim window")
	check(g.claims(2).has({"kind":"win","tile":3}) and g.claims(2).has({"kind":"win","tile":0}), "both discards can be won")
	g.resolve({1:{"kind":"pung","tile":0}, 2:{"kind":"win","tile":3}})
	check(g.winner == 2 and g.winning_tile == 3 and g.rivers[0] == [0], "second discard win beats first discard pung")
	g = Round.new()
	g.augment = Augments.Id.HEROIC
	g.wildcard = 33
	g.hands = [waiting.duplicate(), waiting.duplicate(), waiting.duplicate(), []]
	g.wall = [22,3,3]
	g._draw(0)
	check(g.double_draws == [3,3] and g.wildcard_win_options(0).all(func(o): return o.winning_face == 3 and o.spare == 3), "identical draws remain distinct physical copies")
	g.discard_pair([3,3])
	check(g.claims(1).count({"kind":"win","tile":3}) == 1, "identical discards produce one claim choice")
	g.resolve({1:{"kind":"win","tile":3}, 2:{"kind":"win","tile":3}})
	check(g.winner == 1 and g.rivers[0] == [3], "equal wins use seat order and keep other copy in river")
	g = Round.new()
	g.augment = Augments.Id.HEROIC
	g.wildcard = 33
	g.hands[0] = [4,4,4,9,10,11,18,19,20,27,27,27,31]
	g.wall = [31,21,4,28]
	g._draw(0)
	check(g.declare_kong({"kind":"concealed","tile":4}) and g.drawn == 31 and g.hands[0].size() == 12, "double draw kong takes one supplement")
	check(g.can_self_win() and g.self_win() and g.winning_tile == 31 and g.winning_score.spare == 28 and g.hands[0].size() == 11, "supplement wins with the remaining bonus draw set aside")
	g = Round.new()
	g.augment = Augments.Id.HEROIC
	g.wall = [34,5]
	g._draw(0)
	check(g.drawn == 5 and g.double_draws.is_empty() and g.flowers[0] == [34] and g.discard(5), "last playable tile uses a single discard")

	# A paired turn may also be interrupted before the supplement is taken.
	for pair in [[3,23],[23,3],[3,3]]:
		g = Round.new()
		g.augment_pools[0] = [Augments.Id.HEROIC,Augments.Id.PATH]
		g.wildcard = 33
		g.hands[0] = [4,4,4,9,10,11,18,19,20,27]
		g.hands[1] = waiting.duplicate()
		g.melds[0] = [{"kind":"pung","tiles":[3,3,3]}]
		g.wall = [1]+pair
		g._draw(0)
		check(g.declare_kong({"kind":"added","tile":3}),"paired added kong")
		g.resolve({1:{"kind":"win"}})
		check(g.winner==1 and g.rob_kong and g.winning_tile==3 and g.melds[0][0].kind=="pung","robbed kong stays a pung")
		check(g.double_draws.is_empty() and g.hands[0]==[4,4,4,9,10,11,18,19,20,27] and g.rivers[0].is_empty(),"unused pickup is neither carried nor discarded")
	g = Round.new()
	g.augment = Augments.Id.HEROIC
	g.hands[0] = [4,4,4,9,10,11,18,19,20,27,27,27,31]
	g.wall = [34,4,28]
	g._draw(0)
	check(g.declare_kong({"kind":"concealed","tile":4}) and g.phase==Round.Phase.FINISHED and g.hands[0].size()==10 and not g.hands[0].has(28),"empty supplement also sets aside surplus")

func _button(parent: Node, caption: String) -> Button:
	for b in parent.get_children():
		if b is Button and (b.text == caption or b.tooltip_text == caption):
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

func _pick_test_card(id: int) -> void:
	var panel = _panel()
	if id>=59:
		panel.search.text = "#%d" % id
		panel.search.text_changed.emit(panel.search.text)
	var card: Button = _button(panel, Augments.CARDS[id].title)
	while card == null and not _button(panel, "下一页").disabled:
		_click(_button(panel, "下一页"))
		card = _button(panel, Augments.CARDS[id].title)
	_click(card)
	check(panel.selecting and card.disabled, "choice locked during confirmation")
	await panel.chosen

func _table_flow() -> void:
	table=preload("res://table.tscn").instantiate()
	table.store = table.Store.new(":memory:")
	root.add_child(table)
	await process_frame
	table.set_process(false)
	var normal=table.game
	for id in [Augments.Id.DRAGONS,Augments.Id.REFORGE,Augments.Id.PANDORA,Augments.Id.LAST_DANCE]:
		_click(_button(table.controls,"测试模式" if table.normal_game==null else "重选海克斯"))
		var picker=_panel()
		check(picker!=null,"test selector opens")
		await _pick_test_card(id)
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
				var rotation: Dictionary = table.motion.queue[0]
				check(table.motion.bench_flips == {1:Vector2i(rotation.before[0],rotation.after[0])},"only the second occupied slot flips in place")
				check(rotation.duration == 1.35,"rotation keeps the existing playback duration")
				check(Motion.Pandora.changes([7,7],[3,3],[7,7]) == {0:Vector2i(3,7),1:Vector2i(3,7)},"equal physical copies retain their slots")
				check(Motion.Pandora.changes([9,7],[9,3],[9,7]) == {1:Vector2i(3,7)},"unchanged slot stays still")
				table._process(3)
				check(table.motion.bench_flips.is_empty(),"highlight clears before pickup")
				table._process(3)
				var after_draw: Array = table.game.hands[0].duplicate()
				await _drag(Vector2(137,799),_hand_point(0))
				check(table.game.bench==[-1,-1] and table.game.hands[0]==after_draw and table.game.rivers[0].is_empty(),"return on own turn does not discard")
				var g: Round = table.game
				g.phase = Round.Phase.DISCARD
				g.augment_pools[0] = [Augments.Id.WORTH_WAITING,Augments.Id.PANDORA]
				g.hands = [[0,0,1,1,1,9],[],[],[0]]
				g.wildcard = 33
				g.turn = 3
				g.set_bench(0,1)
				g.set_bench(1,1)
				g.discard(0)
				g.resolve({0:{"kind":"pung"}})
				table._refresh()
				table._process(3)
				await _drag(Vector2(70,800),_hand_point(0))
				check(g.bench == [-1,1] and g.phase == Round.Phase.CONVERT,"return one tile without using first-pung conversion")
				_mouse(Vector2(136,800),true)
				_mouse(Vector2(136,800),false)
				check(g.bench == [-1,33] and g.hands[0] == [1,1,9,33] and g.rivers[0].is_empty() and g.phase == Round.Phase.DISCARD, "click remaining bench slot to convert in place")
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


func _new_card_controls() -> void:
	for id in Augments.CARDS:
		if id < Augments.Id.ONES:
			continue
		_click(_button(table.controls,"测试模式" if table.normal_game == null else "重选海克斯"))
		await _pick_test_card(id)
		var g: Round = table.game
		check(g.augment == id, "new card reachable from paginated selector "+str(id))
		if Augments.SUITS.has(id):
			var deal: Dictionary = table.motion.queue[0]
			var locked_count := g.locked_tiles.size()
			check(deal.locks.count(1) == locked_count, "opening lock badges match the actual gift copies")
			if id in [Augments.Id.CHARACTERS, Augments.Id.DOTS, Augments.Id.BAMBOO]:
				check(deal.locks.slice(0,5).count(1) == 5, "five locked gifts stay first through sorting")
		while table.motion.kind() != Motion.Kind.IDLE:
			table._process(3)
		match id:
			Augments.Id.LINKED_PAIRS:
				check(g.phase==Round.Phase.SUIT and g.hands[0].is_empty(),"suit choice precedes the deal")
				_click(_button(table.controls.get_node("AugmentDecision"),"筒"))
				check(g.powers[0].pair_suit==1 and g.hands[0].size()==13+int(g.dealer==0) and g.hands[g.dealer].size()==14,"suit click deals and draws")
			Augments.Id.DEEP_INK,Augments.Id.SOARING_DRAGON,Augments.Id.SEASON_POUCH:
				var panel: Node = table.controls.get_node("AugmentDecision")
				check(g.phase==Round.Phase.SUIT and g.hands[0].is_empty(),"new pre-deal choice")
				var choices := panel.get_children().filter(func(n):return n is Button)
				check(choices.size()==(4 if id==Augments.Id.SEASON_POUCH else 3),"season or suit button count")
				_click(choices[1])
				check(g.powers[0].picks[id]==(35 if id==Augments.Id.SEASON_POUCH else 1) and not g.hands[0].is_empty(),"suit or season retained")
			Augments.Id.FLAWLESS_JADE,Augments.Id.ALL_IN:
				check(g.phase==Round.Phase.PLEDGE,"pledge before first pickup")
				_click(_button(table.controls.get_node("AugmentDecision"),Augments.trait_for(id,"pledge").name))
				check(g.phase==Round.Phase.DISCARD and g.powers[0].abilities[id].accepted,"accept the pledge")
			Augments.Id.AGED_WINE,Augments.Id.MONEY_TREE,Augments.Id.TURNING_SEASONS:
				if g.phase==Round.Phase.PREPARE:
					_click(_button(table.controls.get_node("AugmentDecision"),"本局跳过"))
				check(g.phase==Round.Phase.DISCARD,"skip opening item and resume play")
			Augments.Id.COMEBACK,Augments.Id.WINTER_FRIENDS:
				var panel: Node = table.controls.get_node("AugmentDecision")
				check(g.phase==Round.Phase.PREPARE and g.hands[0].size()==13,"finish preparations before draw")
				if id==Augments.Id.COMEBACK:
					_click(_button(panel,"本局跳过"))
					check(Round.Effects.counter(g.powers[0],id,"转运签")==1,"skip keeps the token")
				else:
					_click(_button(panel,"梅 · 变癞子"))
					var before: int = g.hands[0].count(g.wildcard)
					_click(panel.get_children().filter(func(n): return n is HandTile and not n.disabled)[0])
					_click(_button(panel,"确认使用"))
					check(g.hands[0].count(g.wildcard)>before and Round.Effects.counter(g.powers[0],id,"梅")==0,"confirm pays one opening token")
				check(g.phase==Round.Phase.DISCARD and g.hands[0].size()==13+int(g.dealer==0) and g.hands[g.dealer].size()==14,"opening choice resumes dealer")
			Augments.Id.ONE_STEP:
				g.hands[0] = [0,9,18,30]
				g.drawn = 18
				g.wildcard = 32
				table._refresh()
				await process_frame
				_click(table.item_bar.toggle)
				var panel: Node = table.controls.get_node("AugmentDecision")
				_click(panel.get_children().filter(func(n): return n is HandTile)[0])
				check(g.hands[0][0]==0 and g.item_wait(0,id)==0,"preview is free")
				_click(_button(panel,"确认使用"))
				check(g.hands[0][0]==1 and g.item_wait(0,id)==-1,"one-shot hand edit from item bar")
			Augments.Id.ORACLE:
				g.turn = 0
				g.phase = Round.Phase.DISCARD
				g.hands[0] = [0,1,2,3,4,5,12,13,14,20,21,22,27,28]
				g.melds[0] = []
				g.drawn = 28
				table._refresh()
				var hints := g.recommended_discards(0)
				check(not hints.is_empty() and _hand_buttons().size()==14,"oracle computes recommendations for displayed hand")
				for tile in _hand_buttons():
					check(tile.recommended == hints.has(tile.tile),"local recommendation matches the displayed face")
			Augments.Id.FORGE, Augments.Id.CHEF, Augments.Id.COPY:
				g.hands[0] = [0, 9, 18, 30]
				g.phase = Round.Phase.DISCARD
				g.turn = 0
				g.drawn = 18
				g.wildcard = 32
				table._refresh()
				await process_frame
				_click(table.item_bar.toggle)
				_click(_hand_buttons()[0])
				if id == Augments.Id.COPY:
					_click(_hand_buttons()[1])
				elif id == Augments.Id.CHEF:
					await process_frame
					_click(table.item_bar.suits.get_child(3))
				check(g.powers[0].item_wait != 0 and g.phase == Round.Phase.DISCARD and not g.hands[0].has(0), "item clicks transform selected tile without discarding")
				while table.motion.kind() != Motion.Kind.IDLE:
					table._process(3)
			Augments.Id.PATH:
				g.wall.clear()
				g._draw(0)
				table._refresh()
				_click(_button(table.controls,"跳过动画"))
				_click(_button(table.controls,"下一步"))
				_click(_button(table.controls,"开始下一局"))
				for i in range(5):
					await _drag(_hand_point(0), Layout.augment_slot(i,5).get_center())
				var selected: Array = table.tray.staged.duplicate()
				var previous := g.number
				_click(_button(table.controls,"带入下一盘"))
				check(selected.size() == 5 and g.number == previous + 1 and g._contains_tiles(g.hands[0],selected), "five chosen tiles reach the next deal via settlement")
			Augments.Id.GRAB_BAG:
				var n: int = _hand_buttons().size()
				var incoming: int = g.exchange_pool[0]
				var outgoing: int = _hand_buttons()[0].tile
				var expected: Array = g.hands[0].duplicate()
				expected.erase(outgoing)
				expected.append(incoming)
				expected.sort()
				await _drag(Layout.augment_slot(0,5).get_center(), _hand_point(0))
				check(g.hands[0] == expected and _hand_buttons().size() == n and g.drawn == -1, "drag a generated tile onto hand")
				_click(_button(table.controls,"完成交换"))
				check(g.phase == Round.Phase.DISCARD and not g.dance_finished, "bag finish button resumes dealer")
			Augments.Id.CHARACTERS, Augments.Id.DOTS, Augments.Id.BAMBOO:
				var locks := _hand_buttons().filter(func(b): return b.locked)
				check(locks.size() == 5 and locks.all(func(b): return b.disabled), "five opening copies marked and disabled")
				if id == Augments.Id.CHARACTERS:
					_check_draw_locks(g)
			Augments.Id.STARGAZE:
				g.wall = [16, 13, 14, 13, 34]
				g._draw(0)
				table._refresh()
				var stars = table.controls.get_children().filter(func(n): return n is Stargaze)[0]
				check(stars.slots.map(func(s): return s.tile) == [34,13,14,13,16], "stargaze shows tile faces including flowers")
				_click(stars.slots[0])
				_click(stars.slots[2])
				check(stars.order == [0,1,2,3,4], "clicking tiles leaves wall order alone")
				await _drag(stars.slots[0].get_global_rect().get_center(), Vector2(80,200))
				check(stars.order == [0,1,2,3,4] and stars.slots[0].modulate.a == 1, "cancelling outside tray restores the source")
				await _drag(stars.slots[1].get_global_rect().get_center(), stars.slots[3].get_global_rect().get_center())
				await _drag(stars.slots[0].get_global_rect().get_center(), stars.slots[2].get_global_rect().get_center())
				check(stars.order == [2,3,0,1,4] and stars.slots[2].tile == 34, "drag swaps exactly two physical slots")
				_click(_button(stars,"确认顺序并摸牌"))
				check(g.drawn == 14 and g.wall.back() == 13, "table stargaze swaps physical positions before draw")
			Augments.Id.HEROIC:
				g.hands[0] = [1,2,9,10,11,18,19,20,27,27,27,31,31]
				g.wall = [22,3,0]
				g.wildcard = 33
				g._draw(0)
				check(table.motion.queue.size() == 1 and table.motion.queue[0].indices == [13,14] and table.motion.queue[0].right_count == 2, "both draws animate together directly into the last two slots")
				while table.motion.kind() != Motion.Kind.IDLE:
					table._process(3)
				table._refresh()
				check(table._hand_values().slice(-2) == [0,3], "both draws stay at the right in draw order")
				var buttons := _hand_buttons()
				check(buttons[-2].position.x - buttons[-3].position.x > buttons[-1].position.x - buttons[-2].position.x, "gap precedes the pair")
				_click(_button(table.controls, "自摸胡牌"))
				check(table.win_options.any(func(o): return o.winning_face == 3) and table.win_options.any(func(o): return o.winning_face == 0), "picker lists each natural winning draw")
				_click(_button(table.controls, "返回牌桌"))
				_click(_hand_buttons()[0])
				_click(_hand_buttons()[1])
				_click(_button(table.controls, "打出两张（2/2）"))
				check(g.phase == Round.Phase.CLAIM and g.offered_pair.size() == 2, "two clicks and confirmation submit pair")
			Augments.Id.WORTH_WAITING:
				g.phase = Round.Phase.DISCARD
				g.hands = [[0,0,1,9],[],[],[0]]
				g.wildcard = 33
				g.turn = 3
				g.discard(0)
				g.resolve({0:{"kind":"pung"}})
				table._refresh()
				table._process(3)
				_click(_hand_buttons()[0])
				check(g.hands[0] == [9,33] and g.rivers[0].is_empty() and g.phase == Round.Phase.DISCARD, "first pung click converts without discarding")
		while table.motion.kind() != Motion.Kind.IDLE:
			table._process(3)

func _check_draw_locks(g: Round) -> void:
	g.hands[0] = [1,1,2]
	g.locked_tiles = [1,2]
	g.wildcard = 1
	g.wall = [1]
	g._draw(0)
	table._refresh()
	var draw: Dictionary = table.motion.queue[0]
	check(draw.values == [1,1,1,2] and draw.indices == [2], "drawn wildcard slides beside identical copies")
	check(draw.locks == PackedByteArray([1,0,0,1]), "moving hand keeps badges on the original copies")
	table._process(1)
	var buttons := _hand_buttons()
	for i in range(buttons.size()):
		check(buttons[i].locked == bool(draw.locks[i]), "static hand uses the same lock as the last animation frame")
	g.meld_discard = true
	table._refresh()
	_click(_hand_buttons()[0])
	check(table.motion.queue[0].locked and g.locked_tiles == [2], "lock follows the selected copy during its permitted discard")
