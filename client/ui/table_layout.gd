extends RefCounted

const SEAT_POS := [Vector2.ZERO, Vector2(1249,315), Vector2(720,132), Vector2(191,315)]
const RIVER_ORIGIN := [Vector2(506,460), Vector2(857,334), Vector2(506,185), Vector2(298,334)]
const HAND_FACE := Vector2(68, 93)
const WALL := Vector2(788, 415)

const BENCH_FACE := Rect2(3,3,52,70)

static func bench_slot(index: int) -> Rect2:
	return Rect2(41 + 66 * index,765,58,81)

# Large pools need two rows to leave both seat labels and their badges visible.
static func augment_tray(slots: int) -> Rect2:
	var columns := 10 if slots > 12 else slots
	var width := maxf(310,columns*48+56)
	return Rect2(720-width/2,255 if slots>12 else 292,width,222 if slots>12 else 146)

static func augment_slot(index: int, count: int) -> Rect2:
	var row := index/10 if count>12 else 0
	var columns := mini(10,count-row*10) if count>12 else count
	var x := 700.0 + (index-row*10-(columns-1)*0.5)*48
	return Rect2(x,320+75*row if count>12 else 353.5,40,55)

# Keep the actual drawn copies together, even if they match existing tiles or the joker.
static func right_draws(hand: Array, drawn: int, pair: Array, supplement: bool, separate_single: bool) -> Array:
	if drawn < 0:
		return []
	if pair.is_empty():
		return [drawn] if separate_single else []
	if not supplement:
		return pair
	var remaining := hand.duplicate()
	remaining.erase(drawn)
	var group := []
	for face in pair:
		if remaining.has(face):
			group.append(face)
			remaining.erase(face)
	group.append(drawn)
	return group

static func hand_order(hand: Array, wildcard: int, right: Array) -> Array:
	var order := range(hand.size())
	var drawn_indices := []
	for face in right:
		for i in range(order.size() - 1, -1, -1):
			if hand[order[i]] == face:
				drawn_indices.append(order.pop_at(i))
				break
	order.sort_custom(func(a,b):
		var left: int = -1 if hand[a] == wildcard else hand[a]
		var right_face: int = -1 if hand[b] == wildcard else hand[b]
		return a < b if left == right_face else left < right_face)
	order.append_array(drawn_indices)
	return order

static func hand_slot(index: int, count: int, right_count := 0) -> Rect2:
	var gap := 17 if right_count > 0 else 0
	var start := (1440.0 - (count * 74 - 6 + gap)) / 2
	var x := start + index * 74 + (gap if index >= count - right_count else 0)
	return Rect2(Vector2(x, 758), HAND_FACE)

static func back_slot(seat: int, index: int, count: int) -> Rect2:
	var pos: Vector2 = SEAT_POS[seat] + Vector2(-count * 6.5 + index * 13, 20)
	return Rect2(pos, Vector2(12, 20))

static func revealed_slot(seat: int, index: int, count: int) -> Rect2:
	var width := 21.0
	var start: Vector2 = SEAT_POS[seat] - Vector2(count * width / 2, 55)
	if seat == 2:
		start = Vector2(819 - count * width, 153)
	return Rect2(start + Vector2(index * width, 0), Vector2(width - 1, 29))

static func river_slot(seat: int, index: int, count: int) -> Rect2:
	var columns := 12 if seat in [0,2] else 8
	# Reserve the compass winds above/below and the player's melds below the river.
	var height := 108.0 if seat == 2 else 124.0
	var rows := maxi(1, ceili(float(count) / columns))
	var step := minf(44.0, height / rows)
	var pos: Vector2 = RIVER_ORIGIN[seat] + Vector2(index % columns * 36, (index / columns) * step)
	return Rect2(pos, Vector2(32, step - 4))

static func meld_slot(seat: int, groups: Array, index: int) -> Rect2:
	var width := 25.0 if seat == 0 else 23.0
	var anchor := Vector2(720, 588)
	var start := 0
	var end := groups.size()
	if seat in [1,3]:
		start = (index / 2) * 2
		end = mini(start + 2, groups.size())
		anchor = SEAT_POS[seat] + Vector2(0, 48 + (index / 2) * 38)
	elif seat == 2:
		anchor = Vector2(833, 146)
	var row_width := -7.0
	var offset := 0.0
	for i in range(start, end):
		var span: float = groups[i].tiles.size() * (width + 1) + 6
		row_width += span
		if i < index:
			offset += span
	if seat != 2:
		anchor.x -= row_width / 2
	return Rect2(anchor + Vector2(offset, 0), Vector2(width, width * 1.32))
