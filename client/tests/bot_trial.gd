extends SceneTree

# One line per table, one low-level timing sample per active decision.
# tools/bot_benchmark.py checks every result and pairs complementary seats.
const State = preload("res://game/match_state.gd")
const Round = preload("res://game/round.gd")
const SEATS := [0,1,2,3]
const PAIRS := [[0,1],[0,2],[0,3]]
const NAMES := ["东","南","西","北"]

class TrialRound extends Round:
	var same_floor := false
	var use_normal_selection := false
	var timing := [[],[]]
	var responses := [[],[]]
	var records := []
	var turns := 0

	func hard_bot(seat: int) -> bool:
		return not use_normal_selection and super(seat)

	func bot_claim(seat: int) -> Dictionary:
		var start := Time.get_ticks_usec()
		var answer := super(seat)
		responses[bot_levels[seat]].append(Time.get_ticks_usec()-start)
		return answer

	# Extra control group: keep the original win policy even for hard bots.
	func bot_accepts_win(seat: int, payer: int, fan: int) -> bool:
		if same_floor and hard_bot(seat):
			return normal_accepts_win(seat,payer,fan)
		return super(seat,payer,fan)

	func record_hand() -> Dictionary:
		var row := hand_result()
		records.append([number,dealer,winner,turn if winner>=0 and winner!=turn else -1,
			int(winning_score.get("fan",0)),row.delta,wall.size(),turns])
		turns = 0
		return row

	func standard() -> bool:
		start_hand()
		for _step in 500:
			if phase==Phase.FINISHED:
				record_hand()
				return true
			if phase==Phase.CLAIM:
				var votes := {}
				for seat in 4:
					if seat!=turn: votes[seat]=bot_claim(seat)
				resolve(votes)
				continue
			if phase!=Phase.DISCARD: return false
			var who := turn
			var start := Time.get_ticks_usec()
			var win := bot_self_win()
			var kongs := [] if win else bot_kongs()
			var face := bot_discard() if not win and kongs.is_empty() else -1
			timing[bot_levels[who]].append(Time.get_ticks_usec()-start)
			turns += 1
			if win:
				if not self_win(): return false
			elif not kongs.is_empty():
				if not declare_kong(kongs[0]): return false
			elif not discard(face): return false
		return false

class Trial extends State:
	var commands := [{},{}]
	var normal_draft := false
	var moves := 0
	var last := {}
	var trial := TrialRound.new()

	func _init() -> void:
		# No network spectators during bulk play. Both policies still go
		# through the production move validator, scorer and five-hand draft.
		game = trial
		viewers = []

	func _hand_result() -> Dictionary:
		return trial.record_hand()

	func bot_command(seat: int) -> Dictionary:
		var active := stage=="play" and game.phase==Round.Phase.DISCARD and game.turn==seat
		trial.use_normal_selection = normal_draft and stage in ["draft","between"]
		var before := Time.get_ticks_usec()
		var cmd := super(seat)
		trial.use_normal_selection = false
		var level: int = game.bot_levels[seat]
		if active and not cmd.is_empty():
			trial.timing[level].append(Time.get_ticks_usec()-before)
			trial.turns += 1
		if not cmd.is_empty():
			last = {"seat":seat,"cmd":cmd}
			commands[level][cmd.op] = commands[level].get(cmd.op,0)+1
			moves += 1
			if moves>3000: return {"op":"too_many_moves"}
		return cmd

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()<3 or args[0] not in ["standard","hex","roles"]:
		printerr("usage: -- standard|hex|roles seed count [same_floor] [normal_draft] [one_hard|one_normal]")
		quit(2)
		return
	var mode := args[0]
	var first := int(args[1])
	for trial_seed in range(first,first+int(args[2])):
		var single := args.has("one_hard") or args.has("one_normal")
		for leg in (4 if single else 2):
			var state := Trial.new()
			state.normal_draft = args.has("normal_draft")
			var g := state.trial
			g.same_floor = args.has("same_floor")
			g.rng.seed = trial_seed
			for seat in 4:
				var hard: bool = (seat in PAIRS[trial_seed%3]) != bool(leg)
				if single: hard = (seat==leg) != args.has("one_normal")
				g.bot_levels[seat] = int(hard)
			var ok := false
			if mode=="standard":
				g.number = trial_seed%16
				ok = g.standard()
			else:
				g.multiplayer_names = NAMES
				if mode=="roles":
					state.stage = "characters"
					for seat in 4:
						if not state.move(seat,{"op":"character","value":(trial_seed+seat)%4+1}):
							printerr("FAIL: cannot choose character")
							quit(1)
							return
				else:
					state.draft()
				var result := state.run_bots(SEATS)
				ok = not result.has("error") and state.stage=="finished" and g.records.size()==5
			if not ok or g.scores.reduce(func(a,b): return a+b,0)!=0:
				printerr("FAIL: ",mode," ",trial_seed," leg ",leg," at ",[g.number,g.phase,g.turn,state.stage,state.last])
				quit(1)
				return
			print("TABLE ",JSON.stringify({"seed":trial_seed,"leg":leg,"mode":mode,"levels":g.bot_levels,
				"roles":g.characters,"scores":g.scores,"hands":g.records,"commands":state.commands,"cards":g.augment_pools,
				"times":g.timing,"responses":g.responses,"same_floor":g.same_floor,"normal_draft":state.normal_draft}))
	quit(0)
