extends SceneTree

const Cards = preload("res://game/augments.gd")
const Round = preload("res://game/round.gd")
const Store = preload("res://game/local_store.gd")
const Hex = preload("res://game/local_hex.gd")
const MatchState = preload("res://game/match_state.gd")
const Player = preload("res://tests/local_hex_test.gd")
const Gallery = preload("res://ui/augment_gallery.gd")
const EXAMPLES := "res://../modding/examples"
var failures := 0
var steady: int
var windfall: int
var twilight: int
var renewal: int
var salvage: int

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var original := MatchState.new()
	original.start(Hex.NAMES)
	var before := original.save()
	_validation()
	Cards.load_mods(ProjectSettings.globalize_path(EXAMPLES))
	var loaded := Cards.packs.size()==1 and Cards.CARDS.size()==Cards.official_ids.size()+5 and Cards.errors.is_empty()
	check(loaded,"five sample cards registered atomically")
	if not loaded:
		quit(1)
		return
	steady = Cards.ids["bamboo_school:steady"]
	windfall = Cards.ids["bamboo_school:windfall"]
	twilight = Cards.ids["bamboo_school:twilight"]
	renewal = Cards.ids["bamboo_school:renewal"]
	salvage = Cards.ids["bamboo_school:salvage"]
	check(steady == Cards.Packs.numeric_id("bamboo_school:steady") and int(JSON.parse_string(JSON.stringify(steady)))==steady,"stable ID survives JSON")
	var resumed := MatchState.new()
	check(resumed.restore(before) and resumed.ruleset.is_empty(),"old official-only game still loads")
	for i in range(30):
		resumed.draft()
		for pool in resumed.offers:
			check(pool.all(func(id): return id in Cards.official_ids),"old checkpoint keeps original draft pool")
	var gallery := Gallery.new()
	root.add_child(gallery)
	gallery._filter(4)
	check(gallery.entries.get_child_count()==5 and gallery.next.disabled,"all five mod cards on one page")
	var fourth = gallery.entries.get_child(3)
	check(fourth.card_id == salvage,"gallery order follows manifest")
	fourth.pressed.emit()
	check(gallery.preview.disabled and gallery.preview.card_id == salvage and gallery.caption.text.contains("竹林小课  ·  1.0.0"),"read-only mod preview with source")
	_key(KEY_RIGHT)
	check(gallery.preview.card_id == renewal and gallery.next_card.disabled,"last mod preview")
	_key(KEY_RIGHT)
	check(gallery.preview.card_id == renewal,"preview stays in the active filter")
	_key(KEY_LEFT)
	check(gallery.preview.card_id == salvage and gallery.preview.illustration == Gallery.Choice.Illustrations.icon(salvage),"keyboard updates the large illustration")
	_key(KEY_ESCAPE)
	check(not gallery.detail.visible and gallery.visible and gallery.category == 4,"Esc returns to the extension grid")
	gallery.free()
	_scoring_and_state()
	_play()
	_extra_hooks()
	print("Player packs, isolated state, version lock and five-hand simulation: %d failures." % failures)
	quit(int(failures>0))

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event,true)

func _write(path: String, value: Variant) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()

func _validation() -> void:
	var base := "user://pack-validation"
	var dir := base+"/one"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir+"/augments"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir+"/icons"))
	var manifest := {"id":"example","version":"1.0","name":"测试","api_version":1,"augments":["augments/card.json"]}
	var data := {"id":"card","title":"合法扩展","tier":"silver","rule":"测试卡","icon":"icons/picture.png","effects":[{"on":"on_win","action":"add_fan","value":4}]}
	_write(dir+"/mod.json",manifest)
	_write(dir+"/augments/card.json",data)
	var image := FileAccess.open(dir+"/icons/picture.png",FileAccess.WRITE)
	image.store_buffer(FileAccess.get_file_as_bytes("res://assets/augments/hex_badge.png"))
	image.close()
	var result := Cards.Packs.discover(base,Cards.CARDS)
	check(result.cards.size()==1 and result.cards.values()[0].data.image is Image,"bounded PNG loads as image data")
	var signature: String = result.signature
	data.effects[0].value = 6
	_write(dir+"/augments/card.json",data)
	check(Cards.Packs.discover(base,Cards.CARDS).signature != signature,"changed effect changes signature even at same version")
	data.icon = "ink:%d" % Cards.Catalog.INK_COUNT
	_write(dir+"/augments/card.json",data)
	result = Cards.Packs.discover(base,Cards.CARDS)
	check(result.cards.size()==1 and result.cards.values()[0].data.icon==data.icon,"last built-in illustration loads in an external pack")
	for pair in [["id","official"],["api_version",2],["augments",["../card.json"]],["augments",["augments/card.json","bad.gd"]],["enabled","yes"]]:
		var bad := manifest.duplicate(true)
		bad[pair[0]] = pair[1]
		_write(dir+"/mod.json",bad)
		result = Cards.Packs.discover(base,Cards.CARDS)
		check(result.cards.is_empty() and result.errors.size()==1,"reject bad manifest "+str(pair[0]))
	_write(dir+"/mod.json",manifest)
	for pair in [["id","../foo"],["title",Cards.CARDS[1].title],["tier",4],["rule",42],
			["icon","res://foo.png"],["icon","ink:%d" % (Cards.Catalog.INK_COUNT+1)],["script","evil.gd"],["effects",[]]]:
		var bad := data.duplicate(true)
		bad[pair[0]] = pair[1]
		_write(dir+"/augments/card.json",bad)
		result = Cards.Packs.discover(base,Cards.CARDS)
		check(result.cards.is_empty() and result.errors.size()==1,"reject bad card "+str(pair[0]))
	for effect in [false,{},{"on":"on_win","action":"add_bonus","value":2},{"on":"on_opening","action":"give_tiles","tiles":[34]},
			{"on":"on_win","action":"multiply_fan","value":5},{"on":"on_win","action":"add_fan","value":1.5},
			{"on":"on_pung","action":"add_bonus","value":3,"every":0},{"on":"on_win","action":"add_fan","value":10,"if":{"unknown":true}}]:
		check(Cards.Spec.compile_rules([effect]).has("error"),"reject invalid effect "+str(effect))
	manifest.enabled = false
	_write(dir+"/mod.json",manifest)
	check(Cards.Packs.discover(base,Cards.CARDS).errors.is_empty(),"disabled packs are skipped")

func _scoring_and_state() -> void:
	var g := Round.new()
	g.augment_pools[0] = [steady,renewal,Cards.Id.HEROIC]
	g.rng.seed = 17
	g.start_hand()
	check(g.discard_pair(g.hands[0].slice(0,2)),"two legal discards")
	check(Round.Effects.bonus_for(g.powers[0],steady)==4 and Round.Effects.bonus_for(g.powers[0],renewal)==0,"per-tile bonus isolated from other card")
	for i in range(20):
		Round.Effects.emit(g,0,"before_draw")
		Round.Effects.emit(g,0,"on_discard",{"tile":9,"tiles":[9,9]})
	check(g.powers[0].bonus==43 and g.powers[1].bonus==0,"independent caps, frequency and seat isolation")
	g.wall.clear()
	g._draw(0)
	g.start_hand()
	check(g.powers[0].bonus==4 and Round.Effects.bonus_for(g.powers[0],steady)==0,"match bonus persists, round bonuses reset")
	g = Round.new()
	g.augment_pools[0] = [twilight,windfall,steady]
	g.rng.seed = 50
	g.start_hand()
	check(g.hands[0].count(27)>=2 and g.hands[0].size()==13 and g.wall_preview().size()==3,"gift slots and private reorder")
	check(g.confirm_stargaze([2,0,1]),"resume a mod draw")
	Round.Effects.emit(g,0,"on_discard",{"tile":3,"tiles":[3]})
	var saved := g.powers.duplicate(true)
	for i in range(2):
		var score := {"fan":10,"details":{},"patterns":[],"options":[{"fan":20,"details":{},"patterns":[]}]}
		Round.Effects.score(g,0,score,g.hands[0],3,true,9)
		check(score.fan==34 and score.options[0].fan==54 and g.powers==saved,"add before multiply, all options, no probe side effects")
	g.augment_pools[0] = [salvage]
	g.wildcard = 33
	g.hands[0] = [0,1,2]
	check(g.use_item(0,-1,salvage) and g.item_wait(0,salvage)==10,"custom item and cooldown")

func _play() -> void:
	var db := Store.new(":memory:")
	var initial := Hex.LocalState.new()
	initial.game.multiplayer_names = Hex.NAMES
	initial.game.rng.seed = 445
	initial.draft()
	initial.offers[0] = [twilight,steady,renewal]
	initial.run_bots(Hex.BOTS)
	var checkpoint := initial.save()
	var fields: Array = Marshalls.base64_to_variant(checkpoint)
	check(fields[10] == Cards.signature and not Cards.signature.is_empty(),"checkpoint pins content hash")
	fields[10] = "incompatible"
	var wrong := Marshalls.variant_to_base64(fields)
	var blocked := Store.new(":memory:")
	blocked.save_hex("different",0,wrong)
	var stale := Hex.new(blocked)
	check(not stale.load_room() and stale.error.contains("扩展包") and blocked.progress().state==wrong,"incompatible session cannot damage original")
	check(db.save_hex("sample",0,checkpoint),"seed sample game")
	var session := Hex.new(db)
	check(session.load_room() and session.enter(),"enter sample game")
	var bot_draws := 0
	var replay := false
	for i in range(650):
		var board: Dictionary = session.room.game
		if board.stage == "finished":
			break
		for event in board.events:
			if event.kind == "draw" and event.owner != 0:
				bot_draws += 1
		if i > 5 and not replay:
			session = Hex.new(db)
			check(session.load_room() and session.enter() and session.room.game.cards.has(twilight),"reconnect with mod")
			replay = true
		var cmd := Player.action_for(board)
		if cmd.is_empty() or not session.play(cmd,session.room.rev):
			check(false,"sample match stalled "+str(cmd)+" "+session.error)
			return
	check(replay and bot_draws>0 and session.room.game.stage=="finished" and session.room.game.history.size()==5,"five hands with three bots")
	check(db.records(1)[0].history[0].card_titles[str(twilight)]==Cards.CARDS[twilight].title,"offline title snapshot survives uninstall")

func _extra_hooks() -> void:
	var gift := {"on":"on_opening","action":"give_tiles","tiles":["wildcard"]}
	check(Cards.Spec.compile_rules([gift,gift,gift]).has("error"),"bound promised wildcard search space")
	Cards.register(9999,{"title":"起手组合测试","key":"test:gifts"},Cards.Spec.compile_rules([gift,gift]))
	check(not Cards.can_add([9999],Cards.Id.TRICK_BAG) and Cards.can_add([9999],Cards.Id.ONES),"draft totals promised wildcards")
	var rules := [
		{"on":"on_opening","action":"give_pairs","count":2},
		{"on":"on_claim","action":"chow_from","from":"across"},
		{"on":"on_other_discard","action":"add_bonus","per_tile":true,"if":{"tile_suit":1},"value":3},
		{"on":"on_discard","action":"add_bonus","per_tile":true,"if":{"tile_rank":2},"value":7},
		{"on":"on_meld","action":"add_bonus","if":{"meld_kind":"chow"},"value":4},
		{"on":"on_flower","action":"add_bonus","value":6},
		{"on":"on_item","action":"add_bonus","if":{"is_wildcard":true},"value":2}]
	var id := 9998
	var spec := Cards.Spec.compile_rules(rules)
	check(spec.slots==4,"two distinct pairs reserve four slots")
	Cards.register(id,{"title":"测试触发器","key":"test:combo"},spec)
	check(not Cards.can_add([Cards.Id.SOLO],id),"incompatible claim permissions")
	var g := Round.new()
	g.augment_pools[2] = [id,salvage]
	g.wildcard = 33
	var events := [[],[],[],[]]
	var gifts := [[],[],[],[]]
	Round.Effects.opening(g,[[],[],[],[]],gifts,events)
	check(gifts[2][0]==gifts[2][1] and gifts[2][2]==gifts[2][3] and gifts[2][0]!=gifts[2][2],"generated pair values")
	g.hands = [[0,10],[],[1,2,3,6],[1,2,3]]
	g.double_draws = [0,10]
	g.wall = [11,35,34]
	g.phase = Round.Phase.DISCARD
	check(g.discard_pair([0,10]) and g.powers[2].bonus == 3,"only the matching second discard counts")
	var choice := {"kind":"chow","tile":0,"first":0}
	check(g.claims(2).has(choice) and not g.claims(3).has(choice),"only enabled seats can chow across")
	g.resolve({2:choice})
	check(g.turn==2 and g.powers[2].bonus==7,"referee allows the same cross-table claim")
	check(g.use_item(0,-1,salvage) and g.powers[2].bonus==9,"item hook observes successful conversion")
	g._draw(2)
	check(g.flowers[2]==[34] and g.powers[2].bonus==15,"draw flower hook before supplement")
	Round.Effects.emit(g,2,"on_discard",{"tile":27,"tiles":[27,1]})
	check(g.powers[2].bonus==22,"honors have no rank and second tile qualifies")
