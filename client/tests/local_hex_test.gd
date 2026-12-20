extends SceneTree

const Hex = preload("res://game/local_hex.gd")
const Store = preload("res://game/local_store.gd")
const Round = preload("res://game/round.gd")
const Cards = preload("res://game/augments.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ",message)
		failures += 1

func _initialize() -> void:
	_cancel_and_resume()
	_level()
	_local_character()
	_play_five(219)
	_play_five(580)
	_play_five(701,3)
	_play_five(1001,5)
	_play_five(731,1,Round.Difficulty.HARD)
	print("Offline five-hand matches: %d failures." % failures)
	quit(1 if failures else 0)

func _cancel_and_resume() -> void:
	var db := Store.new(":memory:")
	var first := Hex.new(db)
	check(first.load_room() and first.room.members.size() == 4,"room starts full")
	for seat in range(4):
		check(first.room.members[seat].is_bot == (seat != 0),"only seat zero is human")
	check(first.enter() and first.room.game.ready == 3,"bots pick immediately")
	var second := Hex.new(db)
	check(second.load_room() and second.room.resume_hand == 1 and second.enter(),"return to draft")
	check(first.room.game == second.room.game,"exact offers survive reopening")
	check(not first.play({"op":"pick","value":-1},1) and db.progress().rev == 1,"invalid pick leaves checkpoint intact")
	check(first.end_early() and db.progress().is_empty(),"cancel a draft")
	check(not second.end_early() and db.profile().matches == 0,"stale room cannot end twice")

func _level() -> void:
	var db := Store.new(":memory:")
	var session := Hex.new(db)
	check(db.set_bot_level(1) and session.load_room() and session.enter(),"start with difficult bots")
	check(session.room.game.bot_levels==[1,1,1,1],"use saved preference")
	check(db.set_bot_level(0) and session.load_room() and session.room.bot_level==1,"saved game keeps its difficulty")
	check(session.enter() and session.room.game.bot_levels==[1,1,1,1],"resume without changing level")
	check(session.end_early() and session.load_room() and session.enter(),"start a new room")
	check(session.room.game.bot_levels==[0,0,0,0],"new games use the new preference")

func _local_character() -> void:
	var db := Store.new(":memory:")
	var session := Hex.new(db)
	check(db.set_enabled(Store.SKILLS,true) and session.load_room() and session.enter(),"enable characters without visiting the picker")
	var g: Dictionary = session.room.game
	check(g.stage=="draft" and g.ready==3 and g.characters[0]==Round.Characters.FIRST_PICK,"first checkpoint is already in draft")
	var roster: Array = g.characters.duplicate()
	check(roster.size()==4 and roster.all(func(id):return Round.Characters.profiles.has(id) and roster.count(id)==1) and db.progress().rev==1,"bots fill remaining roles before saving")
	check(db.set_enabled(Store.SKILLS,false) and db.set_preferred_character(4),"switch the menu preference")
	check(session.load_room() and session.enter() and session.room.game.characters==roster,"disabling skills doesn't change a saved roster")
	check(session.end_early() and session.room.character==0,"the next game reflects disabled skills")
	check(session.load_room() and session.enter() and not session.room.game.has("characters"),"off ignores the preference")
	check(db.set_enabled(Store.SKILLS,true) and session.load_room() and session.enter() and not session.room.game.has("characters"),"resuming cannot turn characters on")
	check(session.end_early(),"close the disabled game")
	var legacy := Hex.LocalState.new()
	legacy.start(Hex.NAMES,true)
	check(db.save_hex("old-select",0,legacy.save()),"old save awaiting a pick")
	check(session.load_room() and session.room.character==4 and session.enter(),"continue from the old selection screen")
	check(session.room.game.stage=="draft" and session.room.game.characters[0]==4,"legacy save goes directly to draft")

# Play from the same public decisions as the board, without inspecting the wall.
static func action_for(g: Dictionary) -> Dictionary:
	if g.stage == "draft":
		return {"op":"pick","value":g.offers[0]}
	if g.stage == "between":
		return {"op":"next","tiles":g.carry.slice(0,5)}
	if not g.claims.is_empty():
		return {"op":"claim","value":g.claims.find_custom(func(c): return c.kind == "win")}
	if g.actor != g.seat:
		return {}
	match int(g.phase):
		Round.Phase.DISCARD:
			if g.win:
				return {"op":"win"}
			if g.get("withdraw",false):
				return {"op":"continue_listen"}
			if not g.listen_discards.is_empty():
				return {"op":"listen","tiles":g.listen_discards[0]}
			var playable: Array = g.hand.duplicate()
			if not g.meld_discard:
				for tile in g.locks:
					playable.erase(tile)
			if not g.pair.is_empty():
				return {"op":"discard_pair","tiles":playable.slice(0,2)}
			return {"op":"discard","value":playable[0]}
		Round.Phase.STARGAZE:
			return {"op":"stargaze","tiles":range(g.preview.size())}
		Round.Phase.REFORGE:
			return {"op":"reforge","tiles":g.hand.slice(0,mini(2,g.get("reforge_limit",7)))}
		Round.Phase.EXCHANGE:
			return {"op":"swap","value":0} if g.needs_draw else {"op":"finish_exchange"}
		Round.Phase.CONVERT:
			return {"op":"convert","value":g.hand[0]}
		Round.Phase.SUIT:
			return {"op":"choose_suit","value":g.suits[0]}
		Round.Phase.PLEDGE:
			return {"op":"pledge","value":1,"card":g.effect_card}
		Round.Phase.PREPARE:
			return {"op":"skip_prepare"}
		Round.Phase.SUPPLEMENT:
			return {"op":"supplement","value":0}
	return {}

func _play_five(seed_value: int, role := 0, level := Round.Difficulty.NORMAL) -> void:
	var db := Store.new(":memory:")
	var state := Hex.LocalState.new()
	state.game.multiplayer_names = Hex.NAMES
	state.game.rng.seed = seed_value
	state.game.bot_levels.fill(level)
	if role:
		state.stage = "characters"
		check(state.move(0,{"op":"character","value":role}),"choose human character")
	else:
		state.draft()
	state.run_bots(Hex.BOTS)
	var roster := state.game.characters.duplicate()
	check(db.save_hex("fixture",0,state.save()),"seed a repeatable first deal")
	var session := Hex.new(db)
	check(session.load_room() and session.enter(),"load saved choice")
	var picks := []
	var saw_bots := false
	var used := []
	var resumed := false
	for step in range(600):
		var g: Dictionary = session.room.game
		check(g.bot_levels==[level,level,level,level],"bot difficulty persists across every hand and restore")
		if role: check(g.characters==roster and roster[0]==role,"same roster after every checkpoint")
		if g.stage == "finished":
			break
		check(db.profile().points == 0 and db.profile().matches == 0,"no credit before the fifth finish")
		if g.stage == "draft":
			check(g.ready == 3 and g.offers.size() == 3 and g.number <= 3,"three offers in each of the first three hands")
			for card in g.offers:
				check(Cards.can_add(picks,card),"compatible option")
			picks.append(g.offers[0])
		elif g.stage == "between":
			check(g.history.size() == g.number and g.ready == 3,"three bots ready between hands")
			if g.number == 1:
				_test_early_end(db.progress(),g.scores[0])
		else:
			check(g.cards == picks and g.cards.size() == mini(g.number,3),"1/2/3/3/3 active cards")
			for pool in g.seat_cards:
				check(pool.size() == g.cards.size(),"bots keep their choices too")
			for event in g.events:
				check(event.rev == session.room.rev,"tag every event with this action")
				if event.kind == "draw" and event.owner != 0:
					saw_bots = true
					if event.board.revealed[event.owner].is_empty():
						check(not event.has("tiles"),"a concealed draw stays hidden")
			if not resumed and step > 4:
				var saved := g.duplicate(true)
				session = Hex.new(db)
				check(session.load_room() and session.enter(),"resume live play")
				saved.events = []
				check(session.room.game == saved,"restore all decisions without replaying past moves")
				resumed = true
		var action := action_for(g)
		if role and not g.get("technique",{}).get("groups",[]).is_empty():
			var row: Dictionary = g.technique.groups[0]
			check(g.number not in used,"local checkpoint spends one activation")
			action = {"op":"technique","value":row.choices[0][0],"extra":row.choices[0][1],"tiles":row.tiles}
			used.append(g.number)
		var rev: int = session.room.rev
		if action.is_empty() or not session.play(action,rev):
			check(false,"seed %d step %d blocked on %s: %s" % [seed_value,step,action,session.error])
			return
		check(not session.play(action,rev),"same decision cannot run twice")
	var final: Dictionary = session.room.game
	check(final.stage == "finished" and final.history.size() == 5 and picks.size() == 3,"finish all five hands")
	check(resumed and saw_bots,"play includes reconnect and three bots")
	check(db.profile().points == final.scores[0] and session.room.members[0].points == final.scores[0],"final balance matches the table")
	check(db.profile().matches == 1 and db.progress().is_empty(),"one receipt, no open match")
	check(not session.end_early(),"finished match cannot be settled again")
	check(session.load_room() and not session.room.has("resume_hand"),"fresh room after finish")
	var row: Dictionary = db.records(1)[0]
	if role: check(used.size()>=2,"uses reset after a hand")
	for i in range(5):
		if role: check(PackedInt32Array(row.history[i].characters)==PackedInt32Array(roster),"local history keeps roster")
		check(row.history[i].cards[0].size() == mini(3,i+1),"historical card pools are frozen")
		check(PackedInt32Array(row.history[i].delta) == PackedInt32Array(final.history[i].delta),"save every transfer")
	print("Offline seed ",seed_value," → ",final.scores)

func _test_early_end(checkpoint: Dictionary, points: int) -> void:
	var copy := Store.new(":memory:")
	copy.save_hex("other",0,checkpoint.state)
	var session := Hex.new(copy)
	check(session.load_room() and session.room.between and session.room.pending_points == points,"room shows the pending total after a hand")
	check(session.enter() and session.play({"op":"next"},1),"take a copy into hand two")
	check(session.end_early() and session.room.status == "waiting","end in the next draft")
	check(copy.profile().points == points and copy.records(1)[0].hand_count == 1,"only the completed hand counts")
