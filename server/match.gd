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
		if not move(cmd.seat,cmd.action):
			return {"error":"该操作不符合当前牌局规则"}
	var result := run_bots(Array(PackedInt32Array(cmd.get("bots",[]))))
	if result.has("error"):
		return result
	var views := []
	for seat in range(4):
		views.append(view(seat,result.pending))
	return {"state":save(),"views":views,"stage":stage,"scores":game.scores}
