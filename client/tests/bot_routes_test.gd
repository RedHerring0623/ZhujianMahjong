extends SceneTree

# Cross-check the compact planner against the existing exhaustive evaluator.
# Neither calculation has access to the deck. Include scarce faces and
# exposed copies, where wildcards may have to cover a specific missing tile.
const Tiles = preload("res://game/tiles.gd")
var failures := 0
var checks := 0

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		if failures < 6: printerr("FAIL: ",message)
		failures += 1

func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 80025
	var samples := 160
	var args := OS.get_cmdline_user_args()
	if args: samples = maxi(1,int(args[0]))
	var elapsed := [0,0]
	for i in samples:
		var groups := i%5
		var jok := -1 if i%7==0 else rng.randi_range(0,33)
		var fixed := PackedInt32Array()
		fixed.resize(34)
		var chow := false
		for m in groups:
			var t := rng.randi_range(0,33)
			while fixed[t]: t = (t+1)%34
			if t<27 and t%9<7 and fixed[t+1]+fixed[t+2]==0 and rng.randf()<0.4:
				for k in 3: fixed[t+k] += 1
				chow = true
			else:
				fixed[t] = rng.randi_range(3,4)
		var hand := []
		while hand.size()<14-3*groups:
			var t := rng.randi_range(0,33)
			if jok>=0 and rng.randf()<0.15: t = jok
			if hand.count(t)+fixed[t]<4: hand.append(t)
		var counts := Tiles.counts(hand)
		var unseen := PackedInt32Array()
		for t in 34:
			var left := 4-counts[t]-fixed[t]
			unseen.append(left if i%3==0 else rng.randi_range(0,left))
		var start := Time.get_ticks_usec()
		var full := McrCalculator.discard_routes(counts,unseen,fixed,jok,groups,chow)
		elapsed[0] += Time.get_ticks_usec()-start
		start = Time.get_ticks_usec()
		var fast := McrCalculator.bot_routes(counts,unseen,fixed,jok,groups,chow)
		elapsed[1] += Time.get_ticks_usec()-start
		_check(not full.is_empty() and fast.keys()==full.keys(),"options %d" % i)
		for t in full:
			_check(fast[t].slice(0,2)==full[t],"trial %d discard %d" % [i,t])
		var first: int = hand[0]
		counts[first] -= 1
		var kept := McrCalculator.bot_routes(counts,unseen,fixed,jok,groups,chow)
		_check(kept.size()==1 and kept[-1]==fast[first],"pass vs discard %d" % i)
	_check(McrCalculator.bot_routes([],[],[],33,0,false).is_empty(),"reject bad sizes")
	var empty := Tiles.counts([])
	var four := empty.duplicate()
	four.fill(4)
	var bad := Tiles.counts([0,0,0,0,0,1,2,3,4,5,6,7,8])
	_check(McrCalculator.bot_routes(bad,four,empty,0,0,false).is_empty(),"reject excessive joker budget")
	print("Planner parity: ",checks," checks, ",failures," failures. Exhaustive / compact us ",elapsed)
	quit(int(failures>0))
