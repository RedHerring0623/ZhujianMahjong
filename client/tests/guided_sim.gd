extends SceneTree

const Round = preload("res://game/round.gd")
const Cards = preload("res://game/augments.gd")

# -- <first seed> <hands> <card id> [fan,pair,set,win] [hold percent] [diagnostics] [mixed]
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var start := int(args[0])
	var count := int(args[1])
	var card := int(args[2])
	var wins := 0
	var self_draws := 0
	var within := 0
	var draws := 0
	var net := 0
	var fan := 0
	var exhaustive := 0
	var win_draws := []
	var pools := [0,0,0,0,0,0,0]
	var masks := PackedInt32Array()
	masks.resize(16)
	var paced := [0]
	var ready_times := []
	var ready_to_self := []
	var winning_fans := []
	var diagnostics := args.size()>5 and args[5]=="diagnostics"
	var samples := []
	for seed_value in range(start,start+count):
		var g := Round.new()
		var seat := seed_value % 4
		g.rng.seed = seed_value
		g.powers[seat].augment = card
		if args.has("mixed"):
			var opponents := [Cards.Id.QUICK_START,Cards.Id.DRAGONS,Cards.Id.HEROIC]
			for offset in range(1,4):
				g.powers[(seat+offset)%4].augment = opponents[(offset-1+seed_value/4)%3]
		if args.size() > 3:
			g.guided_weights = Array(args[3].split(",")).map(func(s): return int(s))
		if args.size() > 4:
			g.guided_hold_percent = int(args[4])
		var counter := [0]
		var first_ready := [-1]
		var observe_ready := func():
			if diagnostics and first_ready[0]<0 and _live_wait(g,seat):
				first_ready[0] = counter[0]
		var opening_ready := func(_tiles): observe_ready.call()
		g.opening_dealt.connect(opening_ready)
		g.guided_draw_selected.connect(func(_seat, _pool, available, held):
			masks[available] += 1
			paced[0] += int(held))
		var observe := func(who, _tiles):
			if who == seat and g.powers[seat].active_draws > counter[0]:
				counter[0] = g.powers[seat].active_draws
				if card == Cards.Id.GUIDED_DRAW and g.last_guided_pool >= 0:
					pools[g.last_guided_pool] += 1
		g.tiles_drawn.connect(observe)
		g.start_hand()
		var steps := 0
		while g.phase != Round.Phase.FINISHED:
			steps += 1
			if steps > 400:
				printerr("stalled seed ", seed_value)
				quit(1)
				return
			if g.phase == Round.Phase.CLAIM:
				var choices := {}
				for who in range(4):
					choices[who] = g.bot_claim(who)
				g.resolve(choices)
			elif g.can_self_win(Round.BOT_MIN_FAN):
				g.self_win()
			elif not g.bot_kongs().is_empty():
				g.declare_kong(g.bot_kongs()[0])
			elif not g.double_draws.is_empty():
				var first := g.bot_discard()
				g.discard_pair([first,g.bot_discard(first)])
				if g.turn==seat:
					observe_ready.call()
			else:
				var actor := g.turn
				g.discard(g.bot_discard())
				if actor == seat:
					observe_ready.call()
		g.tiles_drawn.disconnect(observe)
		g.opening_dealt.disconnect(opening_ready)
		if first_ready[0]>=0:
			ready_times.append(first_ready[0])
		draws += int(counter[0])
		net += int(g.scores[seat])
		exhaustive += int(g.winner == -1)
		if g.winner == seat:
			wins += 1
			self_draws += int(g.result.begins_with("自摸"))
			within += int(counter[0] <= 20)
			fan += int(g.winning_score.fan)
			winning_fans.append(int(g.winning_score.fan))
			if first_ready[0]>=0 and g.result.begins_with("自摸"):
				ready_to_self.append(counter[0]-first_ready[0])
			win_draws.append(counter[0])
		samples.append([counter[0],int(g.winner==seat),g.scores[seat]])
	print(JSON.stringify({"hands":count,"wins":wins,"self":self_draws,"within":within,
		"draws":draws,"net":net,"fan":fan,"exhaustive":exhaustive,"win_draws":win_draws,
		"pools":pools,"samples":samples,"masks":Array(masks),"paced":paced[0],"fans":winning_fans,
		"ready_times":ready_times,"ready_to_self":ready_to_self}))
	quit()

func _live_wait(g: Round, seat: int) -> bool:
	var seen := {}
	for face: int in g.wall:
		if face<34 and not seen.has(face):
			seen[face] = true
			if not Round.Scoring.evaluate(g.hands[seat]+[face],g.melds[seat],g.wildcard,
					face,Round.Scoring.SELF_DRAW,posmod(seat-g.dealer,4),g.round_wind()).is_empty():
				return true
	return false
