extends SceneTree

# A complete five-hand match through the same commands as an online seat.
# Encode every human command as JSON and reopen the private save at each stop.
const State = preload("res://game/match_state.gd")
const Cards = preload("res://game/augments.gd")
const Round = State.Round
const BOTS := [1,2,3]
var failures := 0
var scenario := 0
var step := 0
var hands := 0
var restores := 0
var refreshes := 0
var swaps := 0
var held := {}
var win_count := 0
var state: State
var expected := []

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: --seed=%d step=%d %s, seat cards=%s"%[scenario,step,message,state.game.augment_pools])

func _initialize() -> void:
	var start := 31046
	var count := 9
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="): start = int(arg.trim_prefix("--seed="))
		if arg.begins_with("--count="): count = int(arg.trim_prefix("--count="))
	if count<1:
		printerr("FAIL: expected a positive --count")
		quit(1)
		return
	for i in range(count):
		scenario = start+i
		_play()
		if failures: break
		if (i+1)%50==0: print("Completed ",i+1," matches, ",restores," checkpoints")
	print("Five-hand matches: %d hands, %d wins, %d cards, %d restores, %d bonus rerolls, %d swaps, %d failures."%[
		hands,win_count,held.size(),restores,refreshes,swaps,failures])
	quit(int(failures>0))

func _play() -> void:
	state = State.new()
	state.viewers = []
	state.game.rng.seed = scenario
	state.game.multiplayer_names = ["甲","乙","丙","丁"]
	state.draft()
	expected = []
	var played := 0
	var settled := 0
	var scores := [0,0,0,0]
	for index in 1500:
		step = index
		var result := state.run_bots(BOTS)
		if result.has("error"):
			check(false,result.error)
			return
		var original := state.view(0,result.pending)
		var wire: Dictionary = JSON.parse_string(JSON.stringify(original))
		var resumed := State.new()
		resumed.viewers = []
		if not resumed.restore(state.save()):
			check(false,"reopen: "+resumed.restore_error)
			return
		restores += 1
		check(state.game.rng.state==resumed.game.rng.state,"wall RNG changed")
		check(wire==JSON.parse_string(JSON.stringify(resumed.view(0))),"visible decision changed on restore")
		state = resumed
		var g := state.game
		if g.number>played:
			check(g.number==played+1 and g.opening_scores==scores,"opening scores")
			if played>0: check(g.previous_winner==state.history[played-1].winner,"last winner")
			for seat in 4:
				var ids: Array = g.cards_for(seat)
				check(ids.size()==mini(3,g.number),"stack size")
				for i in ids.size():
					check(Cards.can_add(ids.slice(0,i),ids[i]),"illegal held combination")
					held[ids[i]] = true
				for id in g.powers[seat].abilities:
					check(id in ids,"stale ability survived trade")
			check(g.cards_for(0)==expected,"selected or traded card missing")
			played = g.number
		if state.history.size()>settled:
			settled += 1
			check(state.history.size()==settled and settled==played and state.stage in ["between","finished"],"settle exactly once")
			var row: Dictionary = state.history.back()
			for seat in 4:
				check(g.scores[seat]==g.opening_scores[seat]+row.delta[seat],"score delta")
			check(g.scores.reduce(func(a,b):return a+b)==0,"zero sum")
			scores = g.scores.duplicate()
		if state.stage=="finished":
			check(played==5 and state.history.size()==5,"five completed hands")
			win_count += state.history.filter(func(row): return row.winner>=0).size()
			hands += played
			return
		if failures: return
		var command := _command(wire)
		if command.is_empty() or not state.move(0,JSON.parse_string(JSON.stringify(command))):
			check(false,"rejected "+str(command)+" stage="+state.stage+" phase="+str(g.phase))
			return
		if command.op in ["redraft","replace","pick","next"]:
			check(not state.move(0,command),"stale "+command.op+" applied twice")
	check(false,"did not finish")

func _command(view: Dictionary) -> Dictionary:
	if view.stage=="draft":
		var ids := Array(PackedInt32Array(view.offers))
		for id in ids:
			check(Cards.can_add(expected,id),"illegal candidate")
		# Exercise both one-off refreshes and late trades whenever offered.
		var keep := [Cards.Id.KEEN_EYE,Cards.Id.STAR_SWAP]
		for slot in view.extra_slots:
			if ids[int(slot)] not in keep:
				refreshes += 1
				return {"op":"reroll","value":slot}
		for slot in ids.size():
			if view.rerolls[slot] and ids[slot] not in keep:
				return {"op":"reroll","value":slot}
		var pick: int = ids[(scenario+int(view.number))%ids.size()]
		for id in ids:
			if id in keep:
				pick = id
				break
		expected.append(pick)
		return {"op":"pick","value":pick}
	if view.stage=="between":
		if view.has("trade"):
			var trade: Dictionary = view.trade
			var id := int(trade.choices[scenario%trade.choices.size()])
			if not trade.target:
				return {"op":"redraft","value":id}
			if int(view.number)==3 and scenario%2==0:
				return {"op":"replace","value":-1}
			var target := int(trade.target)
			check(Cards.CARDS[target].tier==Cards.CARDS[id].tier and id not in expected,"replacement tier and identity")
			expected[expected.find(target)] = id
			swaps += 1
			return {"op":"replace","value":id}
		return {"op":"next","tiles":view.carry.slice(0,5)}
	if not view.claims.is_empty():
		var choices := state.game.claims(0)
		var locked := choices.find_custom(func(c): return c.kind=="pass_lock")
		var chosen := choices.find(state.game.bot_claim(0)) if locked<0 else locked
		return {"op":"claim","value":chosen}
	var action := state.bot_command(0)
	if action.get("op")=="pledge":
		action.value = scenario%2
	return action
