extends "res://game/match_state.gd"

# One request gets a fresh referee. Only the server sees the full checkpoint
# and all four views. The service delivers each player their own view.
func process_command(cmd: Dictionary) -> Dictionary:
	if cmd.has("names"):
		start(cmd.names)
	else:
		if not restore(cmd.state):
			return {"error":"牌局存档无法读取"}
		if not move(cmd.seat,cmd.action):
			return {"error":"该操作不符合当前牌局规则"}
	var result := run_bots(Array(PackedInt32Array(cmd.get("bots",[]))))
	if result.has("error"):
		return result
	var views := []
	for seat in range(4):
		views.append(view(seat,result.pending))
	return {"state":save(),"views":views,"stage":stage,"scores":game.scores}
