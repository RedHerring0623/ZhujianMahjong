extends RefCounted

const SELF_DRAW := 1
const LAST_COPY := 2
const KONG := 4
const LAST_WALL := 8
const INITIAL := 16
const PACK_TYPES := {"chow":1, "pung":2, "kong":3, "added":3, "concealed":4}

# Existence only, with the actual winning face. Neither risk checks nor a
# targeted draw should enumerate all wildcard scoring divisions.
static func completes(hand: Array, melds: Array, wildcard: int, face: int, self_draw: bool) -> bool:
	if hand.size() != 13-3*melds.size() or face<0 or face>=34:
		return false
	return not McrCalculator.evaluate(PackedInt32Array(hand+[face]),_packs(melds),wildcard,face,
		SELF_DRAW if self_draw else 0,0,0,0,false,true).is_empty()

# A hypothetical winning joker can represent every possible draw. This asks only
# about the hand shape, without looking at the hidden wall or other hands.
static func is_waiting(hand: Array, melds: Array, wildcard: int) -> bool:
	if hand.size() != 13 - 3 * melds.size():
		return false
	var packs := _packs(melds)
	for face in ([wildcard] if wildcard >= 0 else range(34)):
		if not McrCalculator.evaluate(PackedInt32Array(hand + [face]), packs, wildcard, face, SELF_DRAW, 0, 0, 0, false, true).is_empty():
			return true
	return false

# Return an example scoring pattern for each physical winning face. The early
# exit is intentional: the actual win and its bonuses are scored at settlement.
static func wait_patterns(hand: Array, melds: Array, wildcard: int, seat_wind: int, round_wind: int) -> Dictionary:
	var packs := _packs(melds)
	var result := {}
	var tiles := PackedInt32Array(hand)
	tiles.append(0)
	for face in range(34):
		tiles[-1] = face
		var score := McrCalculator.evaluate(tiles,packs,wildcard,face,SELF_DRAW,seat_wind,round_wind,0,false,true)
		if not score.is_empty():
			result[face] = score.details.keys()[0]
	return result

static func evaluate(hand: Array, melds: Array, wildcard: int, win: int, flags := 0, seat := 0, round_wind := 0, flowers := 0, list_options := false, first_win_only := false) -> Dictionary:
	if hand.size() != 14 - 3 * melds.size():
		return {}
	return McrCalculator.evaluate(PackedInt32Array(hand), _packs(melds), wildcard, win, flags, seat, round_wind, flowers, list_options, first_win_only)

static func _packs(melds: Array) -> PackedInt32Array:
	var packs := PackedInt32Array()
	for meld in melds:
		packs.append(PACK_TYPES[meld.kind])
		packs.append(meld.tiles[1]) # Middle rank for a chow, identical faces for a pung or kong.
	return packs
