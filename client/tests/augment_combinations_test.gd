extends SceneTree

# Offline deterministic sweep. Four different triples share each table. Pass
# -- --all [--shard=0/4] for the complete catalog, or --table=N to replay.
# --order=0..5 rotates seat and all six possible orders for each held triple.
# Add --hard to play the same fixtures with the stronger policy.
const MatchState = preload("res://game/match_state.gd")
const Round = preload("res://game/round.gd")
const Cards = preload("res://game/augments.gd")
const SEATS := [0,1,2,3]
var failures := 0
var current := -1
var pools := []
var actions := 0
var wins := 0
var draws := 0
var seed_offset := 0
var permutation := 0
var trace := false
var hard := false

func check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL table %d, --order=%d --seed=%d, pools %s: %s" % [current,permutation,seed_offset,pools,why])

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	trace = "--trace" in args
	hard = "--hard" in args
	var all := "--all" in args
	var shards := 1
	var shard := 0
	var single := -1
	for arg in args:
		if arg.begins_with("--shard="):
			var pair: PackedStringArray = arg.trim_prefix("--shard=").split("/")
			if pair.size()!=2 or not pair[0].is_valid_int() or not pair[1].is_valid_int():
				printerr("FAIL: expected --shard=N/K")
				quit(1)
				return
			shard = int(pair[0])
			shards = int(pair[1])
		if arg.begins_with("--table="): single = int(arg.trim_prefix("--table="))
		if arg.begins_with("--seed="): seed_offset = int(arg.trim_prefix("--seed="))
		if arg.begins_with("--order="): permutation = int(arg.trim_prefix("--order="))
	if permutation<0 or permutation>=6:
		printerr("FAIL: --order must be between 0 and 5")
		quit(1)
		return
	if shards<1 or shard<0 or shard>=shards:
		printerr("FAIL: --shard=N/K requires 0 <= N < K")
		quit(1)
		return
	var start := Time.get_ticks_msec()
	var ids := Cards.official_ids.duplicate()
	ids.sort()
	var triples := []
	var pairs := {}
	for a in ids:
		for b in ids:
			if a<b:
				pairs[[a,b]] = Cards.can_add([a],b)
	for i in ids.size():
		var a: int = ids[i]
		for j in range(i+1,ids.size()):
			var b: int = ids[j]
			for k in range(j+1,ids.size()):
				var c: int = ids[k]
				var ok: bool = pairs[[a,b]] and Cards.can_add([a,b],c)
				if shard==0 and single<0:
					var ac: bool = pairs[[a,c]] and Cards.can_add([a,c],b)
					var bc: bool = pairs[[b,c]] and Cards.can_add([b,c],a)
					if ok!=ac or ok!=bc:
						check(false,"order-dependent draft %d %d %d"%[a,b,c])
				if ok: triples.append([a,b,c])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7522
	for i in range(triples.size()-1,0,-1):
		var j := rng.randi_range(0,i)
		var tmp: Array = triples[i]
		triples[i] = triples[j]
		triples[j] = tmp
	var tables := ceili(triples.size()/4.0)
	var runs := 0
	var tested := 0
	print("%d legal triples, %d tables, shard %d/%d" % [triples.size(),tables,shard,shards])
	for n in range(shard,tables,shards):
		if single>=0 and n!=single: continue
		if single<0 and not all and runs>=32: break
		current = n
		pools = []
		for seat in 4:
			var index := (seat+permutation)%4
			var group: Array = triples[(4*n+index)%triples.size()].duplicate()
			for i in (n+index+permutation)%3: group.append(group.pop_front())
			if permutation>=3: group.reverse()
			pools.append(group)
			tested += int(4*n+index<triples.size())
		if runs%100==0 and all:
			print("table %d, %d completed, %d actions, %d ms" % [n,runs,actions,Time.get_ticks_msec()-start])
		_play()
		runs += 1
		if failures>=10: break
	check(runs>0,"empty run")
	print("Tested %d triples, %d hands, %d wins, %d draws, %d actions, %d ms, %d failures." % [
		tested,runs,wins,draws,actions,Time.get_ticks_msec()-start,failures])
	quit(int(failures>0))

func _play() -> void:
	var s := MatchState.new()
	s.viewers = []
	var g := s.game
	if hard: g.bot_levels.fill(Round.Difficulty.HARD)
	g.number = 3+current%2
	s.total_hands = g.number+1
	g.rng.seed = 37013+current+seed_offset
	for seat in 4:
		g.augment_pools[seat] = pools[seat].duplicate()
		g.powers[seat].augment = pools[seat][0]
	s._start_hand()
	for step in 1000:
		s.advance(SEATS)
		if s.stage=="finished":
			_result(g)
			return
		if g.phase==Round.Phase.CLAIM: continue
		var actor := g.actor()
		var action := s.bot_command(actor)
		if trace: print("step ",step," actor ",actor," ",action," double ",g.double_draws," drawn ",g.drawn," hands ",g.hands[actor]," packs ",g.melds[actor])
		if g.phase==Round.Phase.DISCARD and g.listening(actor) and not g.can_self_win() and not Round.Decisions.can_withdraw(g,actor):
			if not g.discard_pickup():
				check(false,"locked hand could not auto-discard")
				return
		elif action.is_empty() or not s.move(actor,action):
			check(false,"seat %s at step %s phase %s rejected %s" % [actor,step,g.phase,action])
			return
		actions += 1
		for seat in 4:
			var p: Dictionary = g.powers[seat]
			if not g._contains_tiles(g.hands[seat],p.locked_tiles) or not g._contains_tiles(g.hands[seat],p.bench.filter(func(t): return t>=0)):
				check(false,"missing locked or bench copy at step %d seat %d"%[step,seat])
				return
	check(false,"did not terminate")

func _result(g: Round) -> void:
	if trace: print("end ",g.result," winner ",g.winner," turn ",g.turn," offered ",g.offered," double ",g.double_draws," hands ",g.hands," melds ",g.melds)
	if g.winner<0:
		draws += 1
	else:
		wins += 1
		var total: int = g.winning_score.details.values().reduce(func(a,b):return a+b,0)
		check(total==g.winning_score.fan and total>0,"fan breakdown")
	check(g.scores.reduce(func(a,b):return a+b)==0,"zero-sum settlement")
	for seat in 4:
		var aligned: int = g.hands[seat].size()+g.melds[seat].size()*3
		check(aligned==13+int(seat==g.winner),"hand size %d seat %d"%[aligned,seat])
		check(g.hands[seat].all(func(f):return f>=0 and f<34),"hand faces")
		for data in g.powers[seat].abilities.values():
			check(data.counters.values().all(func(n):return n>=0),"no negative balances")
