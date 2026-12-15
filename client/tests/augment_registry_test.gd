extends SceneTree

const Cards = preload("res://game/augments.gd")
const Round = preload("res://game/round.gd")
const Art = preload("res://ui/augment_art.gd")
const Badge = preload("res://ui/augment_badge.gd")
const Choice = preload("res://ui/augment_choice.gd")
var failures := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",what)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var definitions: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Cards.RULES))
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(Cards.Catalog.PATH))
	var count := Cards.Id.size()-1 # NONE is not a card.
	if rows.size() != count or definitions.size() != count or Cards.official_ids.size() != count:
		printerr("FAIL: official catalog mismatch: %d IDs, %d faces, %d rules, %d registered" % [
			count,rows.size(),definitions.size(),Cards.official_ids.size()])
		quit(1)
		return
	var titles := {}
	_check_ink_sheets()
	var badge := Badge.new()
	badge.font = SystemFont.new()
	root.add_child(badge)
	for raw in rows:
		var id := int(raw.id)
		check(Cards.Spec.integer(raw.id,1,99999) and Cards.Id.get(raw.key.to_upper()) == id
			and Cards.ids.get("official:"+raw.key) == id,"preserved id "+raw.key)
		var data: Dictionary = Cards.CARDS[id]
		check(not titles.has(raw.title) and not data.hooks.is_empty(),"unique title and rules "+raw.key)
		titles[raw.title] = true
		check(Cards.Catalog.validate(raw).is_empty(),"valid metadata "+raw.key)
		var texture := Art.icon(id)
		if Cards.Catalog.valid_ink(raw.icon):
			var expected := Art.ink(int(raw.icon.trim_prefix("ink:")))
			check(texture is AtlasTexture and texture.atlas == expected.atlas and texture.region == expected.region,"atlas mapping "+raw.key)
		else:
			check(ResourceLoader.exists(Cards.Catalog.CUSTOM+raw.icon),"project image "+raw.key)
		badge.cards = PackedInt32Array([id])
		for mobile in [false,true]:
			var rows_ui := badge._card_rows(mobile)
			var icons := rows_ui.find_children("*","TextureRect",true,false)
			check(icons.size()==1 and icons[0].texture == texture,"badge uses the same illustration")
			rows_ui.free()
		check(not Cards.can_add([id],id),"duplicate")
		for other in Cards.official_ids:
			check(Cards.can_add([id],other) == Cards.can_add([other],id),"mutual conflict")
			if not Cards.can_add([id],other):
				continue
			var options := 0
			for candidate in Cards.official_ids:
				options += int(Cards.can_add([id,other],candidate))
			check(options>=3,"enough options after any pair")
	badge.free()
	check(not Cards.can_add([Cards.Id.SOLO],Cards.Id.WORTH_WAITING),"cannot require a pung for self-draw only")
	check(not Cards.can_add([Cards.Id.DRAGONS,Cards.Id.PATH],Cards.Id.DOTS),"reserved slots include carry")
	check(not Cards.can_add([Cards.Id.CHARACTERS],Cards.Id.SWAP_CHARACTERS),"locked/replaced suits conflict")
	check(Cards.can_add([Cards.Id.CHARACTERS,Cards.Id.DOTS],Cards.Id.ONES),"13 promised gifts fit")
	_check_reusable_hooks()
	print("Official augment registry, art and hook checks: %d failures." % failures)
	quit(int(failures>0))

func _check_ink_sheets() -> void:
	var regions := {}
	for n in range(1,Cards.Catalog.INK_COUNT+1):
		var texture := Art.ink(n)
		var sheet := texture.atlas
		var area := texture.region
		check(area.size.x > area.size.y and area.has_area()
			and Rect2(Vector2.ZERO,sheet.get_size()).encloses(area),"landscape in bounds ink:%d" % n)
		if not regions.has(sheet):
			regions[sheet] = []
		for other in regions[sheet]:
			check(not area.intersects(other),"overlapping artwork ink:%d" % n)
		regions[sheet].append(area)

func _check_reusable_hooks() -> void:
	# Register aliases with unrelated numeric IDs. No behavior may rely on
	# matching the built-in ID, even in simulations and multi-ability turns.
	var aliases := {}
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Cards.RULES))
	for key in rules:
		var id: int = Cards.ids["official:"+key]
		var alias := Cards.Packs.numeric_id("test:"+key)
		var copy: Dictionary = Cards.CARDS[id]
		var data := {"title":key,"key":"test:"+key,"rule":copy.rule,"icon":copy.icon,"tier":copy.tier,"color":copy.color}
		Cards.register(alias,data,Cards.Spec.compile_rules(rules[key]))
		aliases[key] = alias
		var game := Round.new()
		game.augment = alias
		game.rng.seed = 44
		game.start_hand()
		var reference := Round.new()
		reference.augment = id
		reference.rng.seed = 44
		reference.start_hand()
		check(game.phase == reference.phase and game.hands == reference.hands and game.wall == reference.wall and game.rng.state == reference.rng.state,"aliased opening "+key)
	var g := Round.new()
	g.augment_pools[0] = [aliases.solo,aliases.heroic,aliases.forge]
	g.wildcard = 33
	g.wall = [0,1,2,3,4,5]
	g.hands[0] = [0,1,2]
	g._draw(0)
	check(g.double_draws == [5,4] and g.use_item(0,-1,aliases.forge),"item on double draw")
	check(g.discard_pair([5,4]) and g.powers[0].bonus == 20 and g.item_wait(0,aliases.forge)==6,"per-tile cooldown and score")
	g.augment_pools[0] = [aliases.open_hand,aliases.stargaze,aliases.pandora]
	g._draw(0)
	check(g.can_see_hand(1,0) and g.phase==Round.Phase.STARGAZE,"visibility and draw interrupt")
	check(g.confirm_stargaze([3,2,1,0]) and g.drawn==0 and g.set_bench(0,0),"resume deferred draw")
