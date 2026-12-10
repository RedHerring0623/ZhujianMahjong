extends "res://ui/table_motion.gd"

# Both boards place an observer's snapshot beside each animation in the same FIFO.
# Only the front snapshot may supply the visible tiles while a batch is playing.
var shown := {}

# Drawn copies are taken from the rightmost matching slots, including equal pairs.
func pickup(seat: int, values: Array, count: int, tiles: Array, amount: int, right_count: int, locks: PackedByteArray) -> void:
	var indices := range(count - amount, count)
	if not values.is_empty():
		indices.clear()
		for face in tiles:
			for i in range(count - 1,-1,-1):
				if int(values[i]) == int(face) and not indices.has(i):
					indices.append(i)
					break
	draw_tiles(seat,values,count,indices,right_count,locks)

func attach_frame(view: Dictionary) -> void:
	queue.back()["view"] = view

func present(live: Dictionary) -> void:
	shown = live if actions_ready() else queue[0].get("view", live)
	bench_flips = {}
	if kind() == Kind.AUGMENT and queue[0].id == Augments.Id.PANDORA and not queue[0].after.is_empty():
		var bench: Array = shown.get("bench",[])
		bench_flips = Pandora.changes(bench,queue[0].before,queue[0].after)
		# Returning a tile stays available even during an earlier animation.
		var current: Array = live.get("bench",bench)
		for slot in bench_flips.keys():
			if slot >= current.size() or int(current[slot]) < 0:
				bench_flips.erase(slot)
	marker = Rect2()
	if shown.get("stage") == "play":
		wildcard = int(shown.wildcard)
		var owner := int(shown.get("last_river_seat", -1))
		if kind() == Kind.DISCARD:
			if elapsed >= THROW_DURATION * CONTACT:
				marker = discard_landing()
		elif owner >= 0:
			var count: int = shown.rivers[owner].size()
			if count > 0:
				marker = Layout.river_slot(relative(owner), count - 1, count)
	queue_redraw()

# Show the tile from this step while the button still operates on the live slot.
func bench_face(slot: int, live_face: int) -> int:
	if live_face < 0:
		return -1
	var bench: Array = shown.get("bench",[])
	return int(bench[slot]) if slot < bench.size() else live_face

func relative(owner: int) -> int:
	return posmod(owner - int(shown.seat), 4)

func actions_ready() -> bool:
	return queue.is_empty()

func animates_hand() -> bool:
	return kind() == Kind.DEAL or (kind() == Kind.DRAW and queue[0].seat == 0)

func caption() -> String:
	match kind():
		Kind.DEAL: return "发牌中" if elapsed < SORT_START else "理牌中"
		Kind.DRAW: return "摸牌中"
		Kind.DISCARD: return "出牌中"
		Kind.MELD: return "亮牌中"
		Kind.AUGMENT: return "海克斯生效"
	return ""

func advance(delta: float) -> bool:
	if kind() == Kind.DEAL and elapsed < SORT_START and elapsed + delta >= SORT_START:
		get_parent().queue_redraw()
	return super(delta)

func paint_tiles(canvas: CanvasItem, hide_own_melds := false) -> void:
	for owner in range(4):
		var seat := relative(owner)
		if seat != 0 and kind() != Kind.DEAL:
			var faces: Array = shown.revealed[owner] if shown.has("revealed") else []
			var count := int(shown.counts[owner])
			var flying: bool = kind() == Kind.DRAW and seat == queue[0].seat
			if flying:
				faces = queue[0].values
			for i in range(count):
				if flying and queue[0].indices.has(i):
					continue
				if faces.is_empty():
					Art.back(canvas, Layout.back_slot(seat,i,count))
				else:
					Art.public_face(canvas, Layout.revealed_slot(seat,i,count), faces[i], hovered_face)
		var groups: Array = shown.melds[owner]
		for i in range(groups.size()):
			if seat == 0 and hide_own_melds:
				break
			if kind() == Kind.MELD and seat == queue[0].seat and i == queue[0].index:
				continue
			var slot := Layout.meld_slot(seat,groups,i)
			Art.meld_faces(canvas,slot.position,slot.size,groups[i].tiles,groups[i].kind=="concealed",hovered_face)
		var river: Array = shown.rivers[owner]
		var settled := river.size()
		if kind() == Kind.DISCARD and owner == int(shown.last_river_seat):
			settled -= 1 if queue[0].companion.is_empty() else 2
		for i in range(settled):
			Art.public_face(canvas,Layout.river_slot(seat,i,river.size()),river[i],hovered_face)
