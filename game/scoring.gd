extends RefCounted

const SELF_DRAW := 1
const LAST_COPY := 2
const KONG := 4
const LAST_WALL := 8
const INITIAL := 16
const PACK_TYPES := {"chow":1, "pung":2, "kong":3, "added":3, "concealed":4}

static func evaluate(hand: Array, melds: Array, wildcard: int, win: int, flags := 0, seat := 0, round_wind := 0, flowers := 0, list_options := false) -> Dictionary:
	if hand.size() != 14 - 3 * melds.size():
		return {}
	var packs := PackedInt32Array()
	for meld in melds:
		packs.append(PACK_TYPES[meld.kind])
		packs.append(meld.tiles[1]) # Middle rank for a chow, identical faces for a pung or kong.
	return McrCalculator.evaluate(PackedInt32Array(hand), packs, wildcard, win, flags, seat, round_wind, flowers, list_options)
