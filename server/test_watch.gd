extends SceneTree

const Referee = preload("match.gd")

func _initialize() -> void:
	var judge := Referee.new()
	judge.start(["甲","乙","丙","丁"])
	judge.stage = "play"
	judge.game.melds = [[{"kind":"concealed","tiles":[25,25,25,25]}],
		[{"kind":"pung","tiles":[3,3,3],"private_key":"secret"}],[],[]]
	judge.game.wall = [5,6,7,8]
	judge.game.hands[0] = [17,17,17]
	var table: Dictionary = JSON.parse_string(JSON.stringify(judge.public_table()))
	if table.melds[0][0]!=[-1.0,-1.0,-1.0,-1.0] or table.melds[1][0]!=[3.0,3.0,3.0] or table.wall!=4 or table.has("hands"):
		printerr("FAIL concealed or private material visible")
		quit(1)
		return
	print("Spectator projection hides concealed tiles, wall order and private fields.")
	quit()
