extends "res://game/match_state.gd"

# One request gets a fresh referee. Only the server sees the full checkpoint
# and all four views. The service delivers each player their own view.
func process_command(cmd: Dictionary) -> Dictionary:
	if cmd.has("catalog"):
		return {"signature":Cards.signature,"packs":Cards.packs,"errors":Cards.errors}
	if cmd.has("names"):
		ruleset = cmd.get("modset","")
		if not ruleset.is_empty() and (ruleset != Cards.signature or not Cards.errors.is_empty()):
			return {"error":"服务端扩展包已变更或加载失败，请核对版本。"}
		if not cmd.get("characters",false) is bool:
			return {"error":"角色模式设置无效"}
		var level = cmd.get("bot_level",Round.Difficulty.NORMAL)
		if not Cards.Spec.integer(level,Round.Difficulty.NORMAL,Round.Difficulty.HARD):
			return {"error":"人机难度设置无效"}
		start(cmd.names,cmd.get("characters",false),int(level))
	else:
		if not restore(cmd.state):
			return {"error":restore_error if not restore_error.is_empty() else "牌局存档无法读取"}
		if ruleset != cmd.get("modset",""):
			return {"error":"房间与牌局规则不一致"}
		# resume_bots is internal to the referee connection. Client actions
		# are nested under cmd.action and never choose the controlled seats.
		if not cmd.get("resume_bots",false) and not move(cmd.seat,cmd.action):
			return {"error":"该操作不符合当前牌局规则"}
	var result := run_bots(Array(PackedInt32Array(cmd.get("bots",[]))))
	if result.has("error"):
		return result
	var views := []
	for seat in range(4):
		views.append(view(seat,result.pending))
	var output := {"state":save(),"views":views,"stage":stage,"scores":game.scores}
	if cmd.get("publish",false) and stage!="finished":
		output.audience = public_table()
	return output

# Spectators have no seat, private abilities, hand history or replay backlog.
# Copy only public fields, including at settlement. Concealed kongs stay face down.
func public_table() -> Dictionary:
	var number := maxi(1, game.number+(1 if stage=="draft" else 0))
	var table := {"stage":stage,"number":number,"total_hands":total_hands,"scores":game.scores}
	if stage not in ["play","between"]:
		return table
	var exposed := [[],[],[],[]]
	for seat in 4:
		for meld in game.melds[seat]:
			if meld.kind in ["pung","chow","kong","added"]:
				exposed[seat].append(meld.tiles)
			else:
				exposed[seat].append([-1,-1,-1,-1])
	table.merge({"rivers":game.rivers,"melds":exposed,"dealer":game.dealer,"wall":game.wall.size(),
		"wildcard":game.wildcard,"turn":game.turn,"last_river_seat":game.last_river_seat})
	if stage=="between":
		table.winner = game.winner
		table.delta = history.back().delta
	return table
