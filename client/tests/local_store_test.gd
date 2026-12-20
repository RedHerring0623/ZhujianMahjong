extends SceneTree

const Store = preload("res://game/local_store.gd")
const Round = preload("res://game/round.gd")
const Cards = preload("res://game/augments.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ",message)
		failures += 1

func _initialize() -> void:
	var path := "user://临时积分-" + Store.new_id() + ".sqlite3"
	_run(path)
	check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK,"release the temporary database")
	print("Local SQLite: %d failures." % failures)
	quit(1 if failures else 0)

func _run(path: String) -> void:
	var store := Store.new(path)
	check(store.profile() == {"id":"player","points":0,"matches":0},"create one player")
	check(store.preferred_character()==Round.Characters.FIRST_PICK,"initial character")
	check(store.bot_level()==Round.Difficulty.NORMAL,"fresh profiles use the original policy")
	check(not store.enabled(Store.SKILLS) and store.enabled(Store.VOICES),"local defaults")
	check(store.set_enabled(Store.SKILLS,true) and store.enabled(Store.VOICES),"skills independent from speech")
	check(store.set_enabled(Store.VOICES,false) and not store.set_enabled("invalid",true),"only supported options")
	check(store.set_bot_level(Round.Difficulty.HARD),"remember difficult bots")
	check(not store.set_bot_level(-1) and not store.set_bot_level(2),"reject unknown bot levels")
	check(store.set_preferred_character(4),"remember a character")
	check(not store.set_preferred_character(0) and not store.set_preferred_character(999),"reject unknown characters")
	check(store.records(10).is_empty() and store.progress().is_empty(),"empty ledger and room")
	var g := Round.new()
	g.start_hand()
	check(store.settle_standard("invalid",Store.hand_record(g)).is_empty(),"no unfinished hand")
	g.turn = 0
	g._finish_win(1,0,{"fan":9,"details":{"花龙":8,"无字":1}})
	var loss := Store.hand_record(g)
	var receipt := store.settle_standard("one",loss)
	check(receipt == {"net":-17,"balance":-17},"discard loss can go negative")
	g.start_hand()
	g.turn = 0
	g._finish_win(0,-1,{"fan":8,"details":{"花龙":8}})
	var win := Store.hand_record(g)
	check(store.settle_standard("two",win) == {"net":48,"balance":31},"only charge this hand's delta")
	check(store.settle_standard("one",loss) == receipt,"retry returns its original receipt")
	check(store.settle_standard("one",win).is_empty(),"reject conflicting duplicate")
	g.start_hand()
	g.wall.clear()
	g._draw(0)
	var draw := Store.hand_record(g)
	check(store.settle_standard("draw",draw) == {"net":0,"balance":31},"record a draw")
	store = Store.new(path)
	check(store.profile() == {"id":"player","points":31,"matches":3},"reopen database")
	check(store.preferred_character()==4,"the selected character survives a restart")
	check(store.enabled(Store.SKILLS) and not store.enabled(Store.VOICES),"local options survive a restart")
	check(store.bot_level()==Round.Difficulty.HARD,"bot level survives a restart without affecting points")
	var records := store.records(2,1)
	check(records.size() == 2 and records[0].match_id == "two" and records[1].match_id == "one","page in insertion order")
	check(PackedInt32Array(records[1].history[0].delta) == PackedInt32Array([-17,33,-8,-8]),"round trip all transfers")
	check(records[1].history[0].details.has("无字"),"round trip UTF-8 fan names")

	var other := Store.new(path)
	check(store.save_hex("hex",0,"draft"),"begin a match")
	check(not other.save_hex("other",0,"draft"),"one active room per player")
	check(other.save_hex("hex",1,"next"),"continue in another window")
	check(not store.save_hex("hex",1,"stale"),"stale action rejected")
	check(store.settle_hex("hex",1,[win]).is_empty(),"stale settlement rejected")
	check(store.progress() == {"match_id":"hex","rev":2,"state":"next"},"latest checkpoint preserved")
	check(store.profile().points == 31,"no provisional credit")
	g.augment_pools[0] = [Cards.Id.PANDORA,Cards.Id.CHEF,Cards.Id.COPY]
	var last := Store.hand_record(g)
	g.augment_pools[0].clear()
	var history := [loss,win,draw,loss,last]
	# Fail after consuming the checkpoint and changing the balance to exercise rollback.
	var db := MahjongDatabase.new()
	check(db.open(ProjectSettings.globalize_path(path)),"independent SQLite connection")
	db.query("CREATE TRIGGER test_failure BEFORE INSERT ON settlements BEGIN SELECT RAISE(ABORT,'test rollback'); END",[])
	check(store.settle_hex("hex",2,history).is_empty(),"write failure is reported")
	check(other.profile().points == 31 and other.progress().state == "next","rollback both balance and checkpoint")
	db.query("DROP TRIGGER test_failure",[])
	var total := store.settle_hex("hex",2,history)
	check(total == {"net":14,"balance":45} and store.progress().is_empty(),"five hands credited together")
	check(other.settle_hex("hex",2,history) == total and other.profile().matches == 4,"one final receipt")
	check(not other.save_hex("hex",0,"new"),"cannot resurrect a settled match")
	var row: Dictionary = store.records(1)[0]
	check(row.mode == Store.HEX and row.hand_count == 5 and row.history[4].cards[0].size()==3,"keep full hand history and powers")
	check(store.save_hex("short",0,"between") and store.settle_hex("short",1,[loss]).balance == 28,"early end credits completed hands")
	check(store.save_hex("empty",0,"draft") and store.settle_hex("empty",1,[]).net == 0,"cancel before the first deal")
	check(other.profile() == {"id":"player","points":28,"matches":5} and other.progress().is_empty(),"no phantom receipt for an empty match")
	check(db.query("PRAGMA integrity_check",[])[0].integrity_check == "ok","SQLite integrity")
	db.query("UPDATE local_characters SET character_id=999",[])
	check(store.preferred_character()==Round.Characters.FIRST_PICK,"unavailable role falls back safely")
	# Recreate a version-one ledger from before local character settings.
	db.query("DROP TABLE local_characters",[])
	db.query("DROP TABLE local_bot_preferences",[])
	db.query("DROP TABLE local_options",[])
	var legacy := Store.new(path)
	check(not legacy.enabled(Store.SKILLS) and legacy.enabled(Store.VOICES),"load defaults for older installations")
	check(legacy.preferred_character()==Round.Characters.FIRST_PICK and legacy.set_preferred_character(1),"upgrade an existing database")
	check(legacy.bot_level()==Round.Difficulty.NORMAL and legacy.set_bot_level(Round.Difficulty.HARD),
		"a database without preferences starts on normal and can change difficulty")
	check(legacy.profile()==other.profile() and legacy.profile().points==28 and legacy.profile().matches==5,"upgrade preserves the ledger")
	db.query("PRAGMA user_version=99",[])
	var future := Store.new(path)
	check(future.profile().is_empty() and not future.error.is_empty(),"do not overwrite a future schema")
