extends SceneTree

const Cards = preload("res://game/augments.gd")
const Game = preload("res://game/round.gd")
const MatchState = preload("res://game/match_state.gd")
const Fx = Game.Effects
var failures := 0
var flower: int
var guests: int
var steps: int

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func _initialize() -> void:
	Cards.load_mods(ProjectSettings.globalize_path("res://../modding/advanced"))
	flower = Cards.ids.get("tea_house:flower",0)
	guests = Cards.ids.get("tea_house:guests",0)
	steps = Cards.ids.get("tea_house:steps",0)
	if not flower or not guests or not steps:
		printerr("FAIL: missing advanced examples")
		quit(1)
		return
	_validation()
	_resources()
	_seats()
	_collection()
	print("Augment counters, costs and private checkpoints: %d failures." % failures)
	quit(int(failures>0))

func _validation() -> void:
	var valid := {"on":"on_discard","action":"add_counter","name":"a","value":1}
	for bad in [
			{"on":"on_item","action":"add_counter","name":"a","value":1,"scope":"match"},
			{"on":"on_win","action":"counter_fan","name":"b","value":2},
			{"on":"after_draw","action":"add_bonus","value":1,"distinct":"source"},
			{"on":"on_other_meld","action":"add_bonus","value":1,"distinct":42},
			{"on":"on_win","action":"add_fan","value":1,"if":{"counter_lt":{"a":1.2}}},
			{"on":"on_win","action":"add_fan","value":1,"if":{"own_item":true}},
			{"on":"before_discard","action":"item","kind":"copy","name":"甲","cooldown":1,"cost":{"b":1}},
			{"on":"on_round_end","action":"add_counter","name":"a","value":1}]:
		check(Cards.Spec.compile_rules([valid,bad]).has("error"),"invalid rule "+str(bad))

func _resources() -> void:
	var match_state := MatchState.new()
	match_state.stage = "play"
	var g := match_state.game
	g.augment_pools[0] = [flower,Cards.Id.FORGE]
	g.augment_pools[1] = [flower]
	g.phase = Game.Phase.DISCARD
	g.wildcard = 33
	g.hands[0] = [0,1,2,3,4,5]
	check(g.item_wait(0,flower)==-2 and not g.use_item(0,2,flower),"empty counter disables item")
	Fx.flower(g,2)
	Fx.flower(g,1)
	Fx.flower(g,0)
	var p: Dictionary = g.powers[0]
	check(Fx.counter(p,flower,"花签")==2,"own and other flower events")
	var saved := p.duplicate(true)
	check(g.item_wait(0,flower)==0 and not g.use_item(0,4,flower) and p==saved,"bad target does not consume resources")
	check(g.use_item(0,2,flower) and g.item_wait(0,flower)==2 and Fx.counter(p,flower,"花签")==1,"valid cost and cooldown")
	check(g.use_item(0,-1,Cards.Id.FORGE) and Fx.counter(p,flower,"已簪")==1,"own_item ignores a different card")
	check(_score(g)==15,"unspent counters + match uses")
	var owner = JSON.parse_string(JSON.stringify(match_state.view(0)))
	var other = JSON.parse_string(JSON.stringify(match_state.view(3)))
	check(owner.progress[str(flower)].contains("花签 1") and owner.item_waits[str(flower)]==2,"owner progress and cooldown")
	check(other.progress.is_empty() and not JSON.stringify(other).contains("花签") and not other.has("abilities"),"no private progress in others' events")
	var restored := MatchState.new()
	check(restored.restore(match_state.save()),"restore counter checkpoint")
	g = restored.game
	Fx.discard(g,[1,2],false)
	check(g.item_wait(0,flower)==0 and g.use_item(0,0,flower),"saved counter spendable")
	Fx.flower(g,0)
	Fx.discard(g,[1,2],false)
	check(g.item_wait(0,flower)==-1 and not g.use_item(0,0,flower),"per-hand use cap")
	g.powers[0] = Fx.power(0,g.powers[0])
	check(_score(g)==12 and g.item_wait(0,flower)==-2,"match counter carries, transient counter and usage reset")
	Fx.flower(g,0)
	check(g.item_wait(0,flower)==0,"charges reset")

func _score(g) -> int:
	var result := {"fan":10,"details":{},"patterns":[]}
	var previous = g.powers.duplicate(true)
	Fx.score(g,0,result,g.hands[0],0,true,8)
	check(g.powers==previous,"score probe is pure")
	return result.fan

func _seats() -> void:
	var g := Game.new()
	g.augment_pools[0] = [guests]
	g.phase = Game.Phase.CLAIM
	g.turn = 2
	g.offered = 2
	g.hands[0] = [0,1,0,1,0,1]
	g.wall = [5]
	g.rivers[2] = [2,2,2]
	var chow := {"kind":"chow","first":0}
	for i in range(2):
		check(g.claims(0).has(chow) and g.claims(0).has(chow),"previewing a chow spends nothing")
		g.resolve({0:chow})
		check(g.turn==0 and g.powers[0].bonus==3,"only a new opponent gives bonus")
		g.turn = 2
		g.phase = Game.Phase.CLAIM
		g.offered = 2
	check(not g.claims(0).has(chow),"limited additional directions")
	g.turn = 3
	g.rivers[3] = [2]
	check(g.claims(0).has(chow),"normal direction remains available")
	g.resolve({0:chow})
	check(g.powers[0].bonus==6,"new chow source")

func _collection() -> void:
	var current := MatchState.new()
	current.game.augment_pools[0] = [steps]
	for pair in [[0,9],[1,2],[3,27]]:
		Fx.discard(current.game,pair,false)
	check(_score(current.game)==10,"ignore honors and repeated ranks")
	var restored := MatchState.new()
	check(restored.restore(current.save()),"restore distinct values")
	Fx.discard(restored.game,[9,18],false)
	check(_score(restored.game)==10,"seen ranks persisted")
	Fx.discard(restored.game,[4],false)
	check(_score(restored.game)==16,"first threshold")
	for pair in [[5,6],[7,8]]:
		Fx.discard(restored.game,pair,false)
	check(_score(restored.game)==28,"last threshold excludes the first one")
