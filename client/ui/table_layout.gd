extends RefCounted

const Phone = preload("res://ui/phone.gd")
const SEAT_POS := [Vector2.ZERO, Vector2(1249,315), Vector2(720,132), Vector2(191,315)]
const RIVER_ORIGIN := [Vector2(506,460), Vector2(857,334), Vector2(506,185), Vector2(298,334)]
const HAND_FACE := Vector2(68, 93)
const WALL := Vector2(788, 415)

const BENCH_FACE := Rect2(3,3,52,70)

static func seat_pos(seat: int) -> Vector2:
	if Phone.active and seat in [1,3]:
		var x := 220-Phone.extra*0.84
		return Vector2(1440-x if seat==1 else x,315)
	return SEAT_POS[seat]

static func bench_face() -> Rect2:
	return Rect2(5,3,66,90) if Phone.active else BENCH_FACE

static func bench_slot(index: int) -> Rect2:
	if Phone.active:
		return Rect2(54-Phone.extra+88*index,142,76,99)
	return Rect2(41 + 66 * index,765,58,81)

static func hand_area() -> Rect2:
	return Rect2(-Phone.extra,725,1440+2*Phone.extra,175) if Phone.active else Rect2(180,745,1205,119)

# Large pools need two rows to leave both seat labels and their badges visible.
static func augment_tray(slots: int) -> Rect2:
	var columns := 10 if slots > 12 else slots
	if Phone.active:
		var extent := maxf(410,columns*76+44)
		return Rect2(720-extent/2,223 if slots>12 else 275,extent,278 if slots>12 else 176)
	var width := maxf(310,columns*48+56)
	return Rect2(720-width/2,255 if slots>12 else 292,width,222 if slots>12 else 146)

static func augment_slot(index: int, count: int) -> Rect2:
	var row := index/10 if count>12 else 0
	var columns := mini(10,count-row*10) if count>12 else count
	if Phone.active:
		var left := 687.0+(index-row*10-(columns-1)*0.5)*76
		return Rect2(left,288+103*row if count>12 else 340,66,90)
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
	if Phone.active:
		# Carry can include the fourth tile of several kongs. Leave room for
		# every copy, the detached draw and the Android navigation gesture.
		var stride := minf(109.0,floorf((Phone.bounds().size.x-76-gap)/maxi(1,count)))
		var face := Vector2(stride-7,(stride-7)*1.35)
		var center := 720+(index-(count-1)*0.5)*stride
		center += gap*0.5 if index>=count-right_count else -gap*0.5
		return Rect2(Vector2(center,806)-face/2,face)
	var start := (1440.0 - (count * 74 - 6 + gap)) / 2
	var x := start + index * 74 + (gap if index >= count - right_count else 0)
	return Rect2(Vector2(x, 758), HAND_FACE)

static func _side_limit() -> float:
	return river_slot(3,0,1).position.x-8

static func back_slot(seat: int, index: int, count: int) -> Rect2:
	if Phone.active:
		var anchor := seat_pos(seat)
		var stride := 16.0
		if seat==2:
			anchor.x = minf(anchor.x,471+count*(25-stride/2))
		else:
			# On shorter screens reserve the badge at the outside and the
			# eight-column river at the inside, even for a double draw.
			var inner := _side_limit()
			stride = minf(17,(inner-(110-Phone.extra))/maxi(1,count))
			var center := minf(seat_pos(3).x,inner-count*stride/2)
			anchor.x = 1440-center if seat==1 else center
		var start := anchor+Vector2((index-count*0.5)*stride,23)
		return Rect2(start,Vector2(stride-1,24))
	var pos := seat_pos(seat) + Vector2(-count * 6.5 + index * 13, 20)
	return Rect2(pos, Vector2(12, 20))

static func revealed_slot(seat: int, index: int, count: int) -> Rect2:
	if Phone.active:
		var step := 25.0 if seat==2 else minf(26.0,(278+Phone.extra*0.56)/maxi(1,count))
		var first := seat_pos(seat)-Vector2(count*step*0.5,69)
		if seat == 2:
			first = Vector2(minf(471,821-count*step),152)
		return Rect2(first+Vector2(index*step,0),Vector2(step-1,step*1.32))
	var width := 21.0
	var start: Vector2 = SEAT_POS[seat] - Vector2(count * width / 2, 55)
	if seat == 2:
		start = Vector2(819 - count * width, 153)
	return Rect2(start + Vector2(index * width, 0), Vector2(width - 1, 29))

static func river_slot(seat: int, index: int, count: int) -> Rect2:
	var columns := 12 if seat in [0,2] else 8
	if Phone.active:
		var wide := seat in [0,2]
		var stride := minf(48,36+Phone.extra*0.045)
		var top := 192 if seat==2 else (460 if seat==0 else 329)
		var left := 720.0-(columns*stride-4)/2
		if not wide:
			left = 853 if seat==1 else 591-columns*stride
		var rows_used := maxi(1,ceili(float(count)/columns))
		var line := minf(stride*1.26,(102.0 if wide else 201.0)/rows_used)
		return Rect2(left+index%columns*stride,top+(index/columns)*line,stride-4,line-4)
	# Reserve the compass winds above/below and the player's melds below the river.
	var height := 108.0 if seat == 2 else 124.0
	var rows := maxi(1, ceili(float(count) / columns))
	var step := minf(44.0, height / rows)
	var pos: Vector2 = RIVER_ORIGIN[seat] + Vector2(index % columns * 36, (index / columns) * step)
	return Rect2(pos, Vector2(32, step - 4))

static func meld_slot(seat: int, groups: Array, index: int) -> Rect2:
	var width := 25.0 if seat == 0 else 23.0
	var anchor := Vector2(720, 588)
	if Phone.active:
		width = 31 if seat==0 else 26
		anchor.y = 569
	var start := 0
	var end := groups.size()
	if seat in [1,3]:
		start = (index / 2) * 2
		end = mini(start + 2, groups.size())
		anchor = seat_pos(seat) + Vector2(0, 53 + (index / 2) * 42 if Phone.active else 48 + (index / 2) * 38)
	elif seat == 2:
		# Each meld shortens the top hand by three tiles, freeing that space.
		anchor = Vector2(833-75*groups.size(),151) if Phone.active else Vector2(833,146)
	var row_width := -7.0
	var offset := 0.0
	for i in range(start, end):
		var span: float = groups[i].tiles.size() * (width + 1) + 6
		row_width += span
		if i < index:
			offset += span
	if Phone.active and seat in [1,3]:
		var center := minf(seat_pos(3).x,_side_limit()-row_width/2)
		anchor.x = 1440-center if seat==1 else center
	if seat != 2:
		anchor.x -= row_width / 2
	return Rect2(anchor + Vector2(offset, 0), Vector2(width, width * 1.32))
