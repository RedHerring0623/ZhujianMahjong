extends SceneTree

# Headless soak test. Counters observe completed decisions and never feed
# hidden information back into a bot. Override the trial count after "--".
const State = preload("res://game/match_state.gd")
const Round = preload("res://game/round.gd")
var metrics := {}
var failures := 0

class Trial extends State:
	var mode := "full"
	var timing := []
	var losses := [0,0,0,0]

	func _start_hand() -> void:
		super()
		# Retain draft constraints and bot planning but spend every skill
		# without introducing public marks, effects or a scoring bonus.
		if mode=="spent":
			for seat in 4:
				game.powers[seat].technique = {"kind":game.technique_for(seat).kind,"faces":[]}

	func _hand_result() -> Dictionary:
		if game.winner>=0 and game.winner!=game.turn:
			losses[game.turn]+=1
		return super()

	func bot_command(seat: int) -> Dictionary:
		if stage!="play" or game.phase!=Round.Phase.DISCARD or seat!=game.turn:
			return super(seat)
		var begin := Time.get_ticks_usec()
		var cmd := super(seat)
		timing.append(Time.get_ticks_usec()-begin)
		return cmd

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var count := clampi(int(args[0]),1,1000) if args.size() else Round.Characters.ROSTER.size()
	var start := int(args[1]) if args.size()>1 else 31046
	var mode := args[2] if args.size()>2 else "full"
	if mode not in ["full","spent","classic"]:
		printerr("Expected full, spent or classic")
		quit(1)
		return
	var times := []
	for data in Round.Characters.RULES.values():
		metrics[data.kind] = {"used":0,"won":0,"paid":0,"bonus":0,"net":0,"hits":0,"protected":0,"blocked":0}
	for i in count:
		var state := Trial.new()
		state.mode = mode
		state.viewers = []
		state.stage = "characters"
		state.game.multiplayer_names = ["东","南","西","北"]
		var g := state.game
		g.rng.seed = start+i
		if mode=="classic":
			state.draft()
		else:
			for seat in 4:
				state.move(seat,{"op":"character","value":(i+seat)%Round.Characters.ROSTER.size()+1})
		g.technique_used.connect(_used.bind(g))
		g.technique_resolved.connect(_resolved.bind(g))
		g.tiles_discarded.connect(_discard.bind(g))
		var result := state.run_bots([0,1,2,3])
		times.append_array(state.timing)
		g.technique_used.disconnect(_used)
		g.technique_resolved.disconnect(_resolved)
		g.tiles_discarded.disconnect(_discard)
		var sum := 0
		for seat in 4:
			sum+=g.scores[seat]
			var rule: Dictionary = Round.Characters.RULES[(i+seat)%Round.Characters.ROSTER.size()+1]
			metrics[rule.kind].paid+=state.losses[seat]
			for h in state.history:
				if h.winner!=seat: continue
				metrics[rule.kind].won+=1
				if rule.has("bonus_name") and h.details.has(rule.bonus_name):
					metrics[rule.kind].bonus+=1
			metrics[rule.kind].net+=g.scores[seat]
			if g.cards_for(seat).size()!=3: failures+=1
		if state.history.size()!=5 or state.stage!="finished" or sum!=0 or result.has("error"):
			printerr("FAIL: seed ",start+i," at ",[state.stage,g.number,g.turn,g.phase,result])
			failures+=1
			break
		if (i+1)%10==0: print("Through seed ",start+i)
	var total_wins := 0
	var total_paid := 0
	for key in metrics:
		if mode!="classic": print(key, " ", JSON.stringify(metrics[key]))
		total_wins+=metrics[key].won
		total_paid+=metrics[key].paid
		if mode=="full" and count>=10 and not metrics[key].used: failures+=1
	times.sort()
	if not times.is_empty():
		print(mode," wins ",total_wins,", paid ",total_paid,", ",times.size()," discard decisions, median ",times[times.size()/2]," us, p95 ",times[floori(times.size()*0.95)]," us")
	print("Character matches ",start,"..",start+count-1,": ",failures," failures.")
	quit(int(failures>0))

func _used(seat: int,_text: String,_before: Array,_after: Array,g: Round) -> void:
	metrics[g.technique_for(seat).kind].used+=1

func _resolved(seat: int,_text: String,_faces: Array,g: Round) -> void:
	if g.Technique.status(g,seat,seat).has("earned"):
		metrics[g.technique_for(seat).kind].hits+=1

func _discard(seat: int,_faces: Array,g: Round) -> void:
	var face: int = g.powers[seat].get("protected_discard",-1)
	if face<0: return
	metrics.guard_face.protected+=1
	for other in 4:
		if other!=seat and g.may_claim_win(other) and Round.Scoring.completes(g.hands[other],g.melds[other],g.scoring_wildcard(other),face,false):
			metrics.guard_face.blocked+=1
			break
