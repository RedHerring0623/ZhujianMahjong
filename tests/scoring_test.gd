extends SceneTree

const Scoring = preload("res://game/scoring.gd")
const Guide = preload("res://game/fan_guide.gd")
const Round = preload("res://game/round.gd")
var seen := {}
var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", message)

func tiles(notation: String) -> Array:
	var result := []
	var digits := []
	for ch in notation:
		if ch.is_valid_int():
			digits.append(int(ch)-1)
		else:
			for rank in digits:
				result.append("mpsz".find(ch)*9+rank)
			digits.clear()
	return result

func pack(notation: String, kind: String) -> Dictionary:
	return {"kind":kind,"tiles":tiles(notation)}

func example(name: String, notation: String, melds := [], flags := 0, flowers := 0, wild := -1) -> Dictionary:
	var hand := tiles(notation)
	var result := Scoring.evaluate(hand, melds, wild, hand.back(), flags, 0, 0, flowers)
	var details: Dictionary = result.get("details", {})
	check(details.has(name), "%s / %s => %s" % [name, notation, details])
	var sum := 0
	for pattern in details:
		seen[pattern] = true
		sum += int(details[pattern])
	check(sum == result.get("fan",0), "detail sum")
	return result

func _initialize() -> void:
	var bands := {}
	for entry in McrCalculator.catalog():
		bands[entry.value] = bands.get(entry.value,0)+1
		check(Guide.NOTES.has(entry.name), entry.name)
	check(bands == {88:7,64:6,48:2,32:3,24:9,16:6,12:5,8:9,6:7,4:4,2:10,1:13}, "81 entries in 12 bands")
	for row in [
		["大四喜","11122233344455z"], ["大三元","555666777z12344m"],
		["绿一色","22233344466688s"], ["九莲宝灯","11123456789995m"],
		["连七对","11223344556677m"], ["十三幺","19m19p19s12345677z"],
		["清幺九","111999m111999p11s"], ["小四喜","11122233344z345m"],
		["小三元","55566677z345678m"], ["字一色","11122244455566z"],
		["四暗刻","111444m222p888s44z"], ["一色双龙会","11223355778899m"],
		["一色四同顺","11112222333344p"], ["一色四节高","111222333444m55z"],
		["一色四步高","123234345456m66z"], ["混幺九","111m999p111s11155z"],
		["七对","1122m3344p5566s77z"], ["七星不靠","147m258p3s1234567z"],
		["全双刻","222444m666p888s22p"], ["清一色","12334545678944m"],
		["一色三节高","111222333m456p77z"], ["全大","777999m888p789s77p"],
		["全中","444666m555p456s55s"], ["全小","111333m222p123s22s"],
		["清龙","123456789m345s55p"], ["三色双龙会","123789m123789s55p"],
		["一色三步高","123345567p456s22z"], ["全带五","345555m456p567s55s"],
		["三同刻","333m333p333s456p77z"], ["三暗刻","111m444p666s789m22z"],
		["全不靠","147m258p369s12345z"], ["组合龙","147m258p369s55522z"],
		["大于五","678999m789p678s88s"], ["小于五","123444m234p123s33s"],
		["三风刻","111222444z456p77s"], ["花龙","123m456p789s345s66z"],
		["推不倒","123p456s888p999s77z"], ["三色三同顺","123m123p123s789s55z"],
		["三色三节高","222m333p444s678s55z"],
		["混一色","123456789m11155z"], ["三色三步高","123m234p345s777z33p"],
		["五门齐","123m345p789s11155z"], ["双箭刻","555666z123m789p33s"],
		["全带幺","123m789p111s555z11m"], ["平和","123456m234p678s55p"],
		["四归一","111123m567p345s77z"], ["双同刻","222m222p345p567s44z"],
		["断幺","234555m678p456s33s"], ["一般高","123123m456p789s55z"],
		["喜相逢","123m123p456m789s55z"], ["连六","123456m345p678s55z"],
		["老少副","123789m234p567s55z"], ["缺一门","123456789m345s55s"],
		["幺九刻","111m222p456s789p33m"], ["边张","123456p789s55z12m3m"],
		["坎张","123456p789s55z13m2m"], ["单钓将","123456789m345s5p5p"]
	]:
		example(row[0],row[1],[],Scoring.LAST_WALL)
	var open := pack("333p","pung")
	var concealed := pack("7777s","concealed")
	var kong := pack("9999m","kong")
	var chow := pack("456p","chow")
	example("一色三同顺","123123m456p77z",[pack("123m","chow")])
	example("碰碰和","111m666s22255z",[open])
	example("四杠","22z",[concealed,kong,pack("1111z","kong"),pack("5555z","concealed")])
	example("三杠","345m22z",[concealed,kong,pack("5555z","kong")])
	example("双暗杠","345m678p22z",[concealed,pack("1111z","concealed")])
	example("双明杠","345m678p22z",[kong,pack("1111z","kong")],Scoring.LAST_WALL)
	example("全求人","22z",[open,kong,chow,pack("456s","chow")])
	example("暗杠","123456789m55p",[concealed])
	example("明杠","123456789p55z",[kong])
	example("妙手回春","123345m456p678s55z",[],Scoring.SELF_DRAW|Scoring.LAST_WALL)
	example("海底捞月","123345m456p678s55z",[],Scoring.LAST_WALL)
	example("杠上开花","123456m789p55z",[concealed],Scoring.SELF_DRAW|Scoring.KONG)
	example("抢杠和","123456p789s55z12m3m",[],Scoring.KONG)
	example("和绝张","123456p789s55z12m3m",[],Scoring.LAST_COPY)
	example("不求人","123456789m345s55p",[],Scoring.SELF_DRAW)
	example("自摸","123456789m55z",[open],Scoring.SELF_DRAW)
	example("花牌","123456789m55z",[open],0,3)
	# No fan except the 8-point chicken hand. 6m completes a two-sided wait.
	example("无番和","888567s22z456m",[pack("234p","chow")])
	var low := tiles("234m678p22z564s")
	var exposed := [pack("234p","chow")]
	for flowers in [0,8]:
		var score := Scoring.evaluate(low,exposed,-1,21,0,0,0,flowers)
		check(score.get("fan",0) == 1 + flowers and score.get("details",{}).get("喜相逢",0) == 1, "one non-flower fan qualifies")
	check(Scoring.evaluate(tiles("234m678p22z569s"),exposed,-1,26,0,0,0,8).is_empty(), "flowers cannot complete an invalid hand")
	var wildcard_win := example("连七对","1122334455667m7z",[],0,0,33)
	check(wildcard_win.substitutions == PackedInt32Array([6]), "winning joker maximizes across different shapes")
	example("十三幺","19m19p19s12345776z",[],0,0,33)
	var capped := tiles("12m7z111p222s11z")
	check(Scoring.evaluate(capped,[pack("3333m","kong")],33,33).is_empty(), "no virtual fifth copy")
	var four := example("一色四节高","1122334455m7777z",[],0,0,33)
	check(four.substitutions.size() == 4 and four.fan > 88, "four jokers beat the alternative 88-fan shifted pairs")
	for name in Guide.NOTES:
		check(seen.has(name),"missing positive fixture: "+name)
	_test_assignments()
	_test_multi_joker_forms()
	_test_win_options()
	_test_physical_events()
	print("Verified positive scoring coverage %d/81; failures %d." % [seen.size(),failures])
	quit(1 if failures else 0)

func _test_assignments() -> void:
	# Enumerate ordered assignments outside the native search. The physical
	# winning joker is assigned explicitly, including when its mate differs.
	for notation in ["123345m456p66z77z7s", "112233445566m77z", "19m19p19s12345677z"]:
		var hand := tiles(notation)
		var first := hand.find(33)
		var second := hand.rfind(33)
		var expected := 0
		for a in range(34):
			for b in range(34):
				var concrete := hand.duplicate()
				concrete[first] = a
				concrete[second] = b
				var win: int = concrete[-1]
				var scored := Scoring.evaluate(concrete, [], -1, win, Scoring.SELF_DRAW)
				expected = maxi(expected, scored.get("fan",0))
		var scored := Scoring.evaluate(hand, [], 33, hand[-1], Scoring.SELF_DRAW)
		check(scored.get("fan",0) == expected, "ordered wildcard search " + notation)

# Each fixture must retain its concrete special form through multi-joker pruning,
# including knitted straights with an exposed kong.
func _test_multi_joker_forms() -> void:
	for row in [
		["七对", "1122m3344p5566s11z", []],
		["十三幺", "19m19p19s12345677z", []],
		["七星不靠", "147m258p3s1234567z", []],
		["全不靠", "147m258p369s12345z", []],
		["组合龙", "147m258p369s55z", [pack("1111z", "kong")]],
	]:
		var hand := tiles(row[1])
		# Five of characters is absent from each concrete hand.
		for i in [0, 5, hand.size()-1]:
			hand[i] = 4
		var score := Scoring.evaluate(hand, row[2], 4, 4, 0, 0, 0, 0, true)
		var options: Array = score.get("options", [])
		check(options.any(func(option): return option.details.has(row[0])), "three-joker " + row[0])

func _test_win_options() -> void:
	var hand := tiles("1122334455667m7z")
	var options: Array = Scoring.evaluate(hand, [], 33, 33, Scoring.SELF_DRAW, 0, 0, 2, true).options
	check(options.size() == 7, "all seven distinct divisions and assignments")
	check(options[0].fan == 91 and options[0].details.has("连七对"), "best first, flowers counted once")
	check(options[0].included.get("七对") == 24 and not options[0].details.has("七对"), "seven pairs shown within shifted pairs")
	var previous := int(options[0].fan)
	var unique := {}
	for score in options:
		if score.groups.size() == 5:
			check(not score.included.has("七对"), "regular division does not inherit seven-pairs reveal")
		for name_text in score.included:
			check(not score.details.has(name_text), "a pattern is shown only once")
		var key := str([score.groups, score.substitutions, score.win_as])
		check(not unique.has(key) and score.fan <= previous, "unique divisions in descending order")
		unique[key] = true
		previous = score.fan
		var reconstructed := []
		for group in score.groups:
			reconstructed.append_array(group)
		var concrete := hand.duplicate()
		concrete[-1] = score.win_as
		concrete.sort()
		reconstructed.sort()
		check(concrete == reconstructed and score.substitutions[0] == score.win_as, "groups agree with wildcard assignment")

	var g := Round.new()
	g.phase = Round.Phase.DISCARD
	g.wildcard = 33
	g.turn = 1
	g.wall = [8,9]
	g.hands[1] = [33]
	g.drawn = 33
	g.melds[1] = [pack("777z","pung")]
	g.hands[0] = tiles("1122334455667m")
	g.declare_kong({"kind":"added","tile":33})
	var rob_options := g.wildcard_win_options(0)
	var index := rob_options.size()-1
	check(index > 0 and rob_options[index].details.has("抢杠和"), "robbed wildcard offered as a selectable win")
	g.resolve({0:{"kind":"win"}}, {0:index+1})
	check(g.phase == Round.Phase.CLAIM and g.hands[1] == [33], "invalid selection leaves claim intact")
	g.resolve({0:{"kind":"win"}}, {0:index})
	check(g.winner == 0 and g.winning_score == rob_options[index] and g.melds[1][0].kind == "pung", "settle selected rob-kong option")

	# Seat 3 is closer to seat 2's discard than the player at seat 0.
	g = Round.new()
	g.phase = Round.Phase.DISCARD
	g.wall = [8,9]
	g.turn = 2
	g.wildcard = 33
	g.hands[0] = tiles("1122334455667m")
	g.hands[2] = [33]
	g.hands[3] = tiles("123456p789s555z2z")
	g.discard(33)
	var closer_score := g._score(3,33)
	g.resolve({0:{"kind":"win"}, 3:{"kind":"win"}}, {0:1})
	check(g.winner == 3 and g.winning_score == closer_score, "closer winner keeps its own automatic score")

func _test_physical_events() -> void:
	var g := Round.new()
	g.wall = [8,34,41]
	g._draw(0)
	check(g.drawn == 8 and g.flowers[0] == [41] and g.wall == [34], "draw flower then replace from tail")
	g._draw(1)
	check(g.phase == Round.Phase.FINISHED and g.flowers[1] == [34], "last flower exhausts wall")
	g = Round.new()
	g.wall = [34,3,20]
	g._draw(0,true)
	check(g.drawn == 3 and not g.kong_draw, "flower after kong clears kong-win flag")
	g = Round.new()
	g.wall = [8,9]
	g.hands[0] = tiles("123456p789s55z12m")
	g.rivers[2] = [2,2,2]
	g.turn = 1
	g.hands[1] = [2]
	g.phase = Round.Phase.DISCARD
	g.discard(2)
	g.resolve({0:{"kind":"win"}})
	check(g.winner == 0 and g.winning_score.details.has("和绝张"), "real fourth copy survives claim removal")
