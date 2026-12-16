extends RefCounted

# Each space separates a group. + marks an exposed meld, - a concealed kong.
# * precedes the winning tile, which otherwise defaults to the last loose tile.
# Tests score all 81 examples with the actual MCR engine, East seat in East round.
const Scoring = preload("res://game/scoring.gd")
const GROUPS := {
	"特殊和型":{
		"九莲宝灯":"1112345678999m 5m",
		"连七对":"11m 22m 33m 44m 55m 66m 77m",
		"十三幺":"19m 19p 19s 1234567z 7z",
		"七对":"11m 22m 33p 44p 55s 66s 77z",
		"七星不靠":"147m 258p 3s 1234567z",
		"全不靠":"147m 258p 369s 12345z",
		"组合龙":"147m 258p 369s 555z 22z",
		"无番和":"+234p 888s 567s 22z 456m",
	},
	"花色与点数":{
		"绿一色":"222s 333s 444s 666s 88s",
		"清幺九":"111m 999m 111p 999p 11s",
		"混幺九":"111m 999p 111s 111z 55z",
		"全双刻":"222m 444m 666p 888s 22p",
		"清一色":"123m 345m 456m 789m 44m",
		"全大":"777m 999m 888p 789s 77p",
		"全中":"444m 666m 555p 456s 55s",
		"全小":"111m 333m 222p 123s 22s",
		"全带五":"345m 555m 456p 567s 55s",
		"大于五":"678m 999m 789p 678s 88s",
		"小于五":"123m 444m 234p 123s 33s",
		"推不倒":"123p 456s 888p 999s 77z",
		"混一色":"123m 456m 789m 111z 55z",
		"五门齐":"123m 345p 789s 111z 55z",
		"全带幺":"123m 789p 111s 555z 11m",
		"断幺":"234m 555m 678p 456s 33s",
		"缺一门":"123m 456m 789m 345s 55s",
		"无字":"123m 456m 333p 678s 55p",
	},
	"风牌与箭牌":{
		"大四喜":"111z 222z 333z 444z 55z",
		"大三元":"555z 666z 777z 123m 44m",
		"小四喜":"111z 222z 333z 44z 345m",
		"小三元":"555z 666z 77z 345m 678m",
		"字一色":"111z 222z 444z 555z 66z",
		"三风刻":"111z 222z 444z 456p 77s",
		"双箭刻":"555z 666z 123m 789p 33s",
		"箭刻":"555z 234m 567s 678p 33p",
		"圈风刻":"111z 234m 567s 678p 33p",
		"门风刻":"111z 345m 456p 678s 22m",
	},
	"顺子组合":{
		"一色双龙会":"123m 123m 55m 789m 789m",
		"一色四同顺":"123p 123p 123p 123p 44p",
		"一色四步高":"123m 234m 345m 456m 66z",
		"一色三同顺":"+123m 123m 123m 456p 77z",
		"清龙":"123m 456m 789m 345s 55p",
		"三色双龙会":"123m 789m 123s 789s 55p",
		"一色三步高":"123p 345p 567p 456s 22z",
		"花龙":"123m 456p 789s 345s 66z",
		"三色三同顺":"123m 123p 123s 789s 55z",
		"三色三步高":"123m 234p 345s 777z 33p",
		"平和":"123m 456m 234p 678s 55p",
		"一般高":"123m 123m 456p 789s 55z",
		"喜相逢":"123m 123p 456m 789s 55z",
		"连六":"123m 456m 345p 678s 55z",
		"老少副":"123m 789m 234p 567s 55z",
	},
	"刻子与杠":{
		"四杠":"-7777s +9999m +1111z -5555z 22z",
		"四暗刻":"111m 444m 222p 888s 44z",
		"一色四节高":"111m 222m 333m 444m 55z",
		"三杠":"-7777s +9999m +5555z 345m 22z",
		"一色三节高":"111m 222m 333m 456p 77z",
		"三同刻":"333m 333p 333s 456p 77z",
		"三暗刻":"111m 444p 666s 789m 22z",
		"三色三节高":"222m 333p 444s 678s 55z",
		"碰碰和":"+333p 111m 666s 222z 55z",
		"双暗杠":"-7777s -1111z 345m 678p 22z",
		"双明杠":"+9999m +1111z 345m 678p 22z",
		"四归一":"111m 123m 567p 345s 77z",
		"双同刻":"222m 222p 345p 567s 44z",
		"双暗刻":"111m 555p 234s 789m 22z",
		"暗杠":"-7777s 123m 456m 789m 55p",
		"幺九刻":"111m 222p 456s 789p 33m",
		"明杠":"+9999m 123p 456p 789p 55z",
	},
	"和牌方式":{
		"妙手回春":"123m 345m 456p 678s 55z",
		"海底捞月":"123m 345m 456p 678s 55z",
		"杠上开花":"-7777s 123m 456m 789p 55z",
		"抢杠和":"123p 456p 789s 55z 123m",
		"全求人":"+333p +9999m +456p +456s 22z",
		"不求人":"123m 456m 789m 345s 55p",
		"和绝张":"123p 456p 789s 55z 123m",
		"门前清":"234m 555m 678p 456s 33s",
		"边张":"123p 456p 789s 55z 123m",
		"坎张":"123p 456p 789s 55z 1*23m",
		"单钓将":"123m 456m 789m 345s 55p",
		"自摸":"+333p 123m 456m 789m 55z",
		"花牌":"+333p 123m 456m 789m 55z",
	},
}
const CONDITIONS := {
	"妙手回春":Scoring.SELF_DRAW | Scoring.LAST_WALL,
	"海底捞月":Scoring.LAST_WALL,
	"杠上开花":Scoring.SELF_DRAW | Scoring.KONG,
	"抢杠和":Scoring.KONG, "和绝张":Scoring.LAST_COPY,
	"不求人":Scoring.SELF_DRAW, "自摸":Scoring.SELF_DRAW,
}

static func parse(example: String, title: String) -> Dictionary:
	var result := {"hand":[],"melds":[],"groups":[],"win":-1,"flags":CONDITIONS.get(title,0),
		"flowers":int(title=="花牌")}
	for part in example.split(" "):
		var tiles := []
		var base := "mpsz".find(part[-1])*9
		for ch in part:
			if ch.is_valid_int():
				tiles.append(base+int(ch)-1)
			elif ch=="*":
				result.win = result.hand.size()+tiles.size()
		if part[0] in ["+","-"]:
			var kind := "pung" if tiles[0]==tiles[1] else "chow"
			if tiles.size()==4:
				kind = "concealed" if part[0]=="-" else "kong"
			result.melds.append({"kind":kind,"tiles":tiles})
		else:
			result.hand.append_array(tiles)
			result.groups.append(tiles)
	if result.win<0:
		result.win = result.hand.size()-1
	return result

static func catalog() -> Array:
	var index := {}
	for category in GROUPS:
		for title in GROUPS[category]:
			index[title] = {"category":category,"example":parse(GROUPS[category][title],title)}
	var entries := McrCalculator.catalog()
	for entry in entries:
		entry.merge(index[entry.name])
	return entries
