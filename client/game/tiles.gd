extends RefCounted

const SUITS := ["万", "筒", "条"]
const WINDS := ["东", "南", "西", "北"]
const HONORS := ["东", "南", "西", "北", "中", "发", "白"]
const NUMBERS := ["一", "二", "三", "四", "五", "六", "七", "八", "九"]

static func title(tile: int) -> String:
	if tile >= 34:
		return ["春", "夏", "秋", "冬", "梅", "兰", "竹", "菊"][tile - 34]
	if tile >= 27:
		return HONORS[tile - 27]
	return NUMBERS[tile % 9] + SUITS[tile / 9]

static func counts(hand: Array) -> Array[int]:
	var result: Array[int] = []
	result.resize(34)
	result.fill(0)
	for tile: int in hand:
		result[tile] += 1
	return result

static func win_type(hand: Array, meld_count: int) -> String:
	if hand.size() != 14 - 3 * meld_count:
		return ""
	var count := counts(hand)
	var pairs := 0
	for n in count:
		if n > 4:
			return ""
		pairs += n / 2
	if meld_count == 0 and pairs == 7:
		return "七对"
	return "四组一对" if fits_sets(count, true, true) else ""

static func fits_sets(count: Array, needs_pair: bool, allow_chows: bool) -> bool:
	if not needs_pair:
		return _all_sets(count, allow_chows)
	for tile in range(count.size()):
		if count[tile] >= 2:
			count[tile] -= 2
			var done := _all_sets(count, allow_chows)
			count[tile] += 2
			if done:
				return true
	return false

static func _all_sets(count: Array, allow_chows: bool) -> bool:
	for i in range(count.size()):
		if count[i] == 0:
			continue
		if count[i] >= 3:
			count[i] -= 3
			var done := _all_sets(count, allow_chows)
			count[i] += 3
			if done:
				return true
		if allow_chows and i < 27 and i % 9 <= 6 and count[i + 1] > 0 and count[i + 2] > 0:
			for j in range(i, i + 3):
				count[j] -= 1
			var done := _all_sets(count, allow_chows)
			for j in range(i, i + 3):
				count[j] += 1
			return done
		return false
	return true

static func chow_starts(hand: Array, tile: int) -> Array[int]:
	var starts: Array[int] = []
	if tile >= 27:
		return starts
	var base := tile - tile % 9
	for first in range(maxi(tile - 2, base), mini(tile, base + 6) + 1):
		var ok := true
		for value in range(first, first + 3):
			if value != tile and not hand.has(value):
				ok = false
		if ok:
			starts.append(first)
	return starts
