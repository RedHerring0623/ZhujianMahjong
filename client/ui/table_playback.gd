extends "res://ui/table_motion.gd"

# Both boards place an observer's snapshot beside each animation in the same FIFO.
# Only the front snapshot may supply the visible tiles while a batch is playing.
var shown := {}
var offered_seat := -1
var offered_river := []

func reset() -> void:
	super()
	offered_seat = -1
	offered_river.clear()

func _remember_river(view: Dictionary) -> void:
	offered_seat = int(view.get("last_river_seat",-1))
	offered_river = view.rivers[offered_seat].duplicate() if offered_seat >= 0 else []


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

# Keep the source even if an augment plays between removal and the meld signal.
# Snapshot at enqueue time, independently of how many HTTP events arrive together.
func attach_frame(view: Dictionary, bot := false) -> void:
	var event: Dictionary = queue.back()
	event.view = view
	# Thinking time is visual only. The referee can still return the whole
	# sequence in a single reply, and human turns keep their usual timings.
	event.bot = bot
	if bot:
		match event.kind:
			Kind.DRAW: event.hold = 0.42
			Kind.DISCARD: event.hold = 0.39
			Kind.MELD: event.hold = 0.10
	match event.kind:
		Kind.DISCARD:
			_remember_river(view)
			# A revealed opponent's hand also sets from_player on the flying tile.
			event.own_discard = offered_seat == int(view.seat)
		Kind.MELD:
			if event.meld_kind in ["chow","pung","kong"] and offered_seat >= 0:
				var seat := posmod(offered_seat - int(view.seat),4)
				var source := Meld.claim_origin(offered_river,view.rivers[offered_seat],event.tiles,event.meld_kind,seat)
				if not source.is_empty() and seat != event.seat:
					event.claim = source
			elif event.meld_kind == "added":
				var owner := posmod(int(event.seat)+int(view.seat),4)
				var previous: Array = view.melds[owner].duplicate(true)
				previous[event.index].tiles.pop_back()
				event.old_groups = previous
				event.old_slot = Layout.meld_slot(event.seat,previous,event.index)
				event.view = _added_view(view,owner,int(event.tiles[3]))
			offered_seat = -1
		Kind.DRAW, Kind.DEAL:
			offered_seat = -1

# The rob-kong decision is over, but the rule signal precedes physical removal
# of the fourth copy. Never change the stored network or rules snapshot.
func _added_view(view: Dictionary, owner: int, face: int) -> Dictionary:
	var frame := view.duplicate(true)
	frame.counts[owner] = int(frame.counts[owner])-1
	if owner != int(frame.seat):
		var revealed: Array = frame.revealed[owner]
		var index := PackedInt32Array(revealed).find(face)
		if index >= 0:
			revealed.remove_at(index)
	elif frame.has("hand"):
		var index := PackedInt32Array(frame.hand).find(face)
		if index >= 0:
			frame.hand.remove_at(index)
		var lock := PackedInt32Array(frame.locks).find(face)
		if lock >= 0:
			frame.locks.remove_at(lock)
		if PackedInt32Array(frame.hand).count(face) < PackedInt32Array(frame.bench).count(face):
			frame.bench[PackedInt32Array(frame.bench).find(face)] = -1
	elif frame.has("values"):
		var index := PackedInt32Array(frame.values).find(face)
		if index >= 0:
			frame.values.remove_at(index)
			frame.locks.remove_at(index)
		elif frame.bench.has(face):
			frame.bench[frame.bench.find(face)] = -1
	return frame

func present(live: Dictionary) -> void:
	if actions_ready():
		_remember_river(live)
	shown = live if actions_ready() else queue[0].get("view", live)
	bench_flips = {}
	if kind() == Kind.AUGMENT and queue[0].get("bench",false) and not queue[0].after.is_empty():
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
			if elapsed >= LAND_TIME:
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

# Relative seat indicated by the compass and the seat header.
func active_seat() -> int:
	if kind() == Kind.MELD and queue[0].has("claim"):
		return queue[0].claim.seat if elapsed < queue[0].duration * Meld.LAND else queue[0].seat
	return relative(int(shown.actor))

func actions_ready() -> bool:
	return queue.is_empty()

func animates_hand() -> bool:
	return kind() == Kind.DEAL or (kind() == Kind.DRAW and queue[0].seat == 0)

func caption() -> String:
	match kind():
		Kind.DEAL: return "发牌中" if elapsed < SORT_START else "理牌中"
		Kind.DRAW: return "摸牌中"
		Kind.DISCARD: return "出牌中"
		Kind.MELD: return queue[0].caption
		Kind.AUGMENT: return "海克斯生效"
		Kind.TECHNIQUE: return queue[0].caption
	return ""

# Reserve enough of the silent beat before a bot acts for the current
# recording. Never delay a human prompt, a skipped step or a result.
func pace_voice(seconds: float) -> void:
	if seconds<=0 or queue.size()<2: return
	var next: Dictionary = queue[1]
	if not next.get("bot",false) or next.kind not in [Kind.DISCARD,Kind.MELD,Kind.TECHNIQUE]: return
	var active: Dictionary = queue[0]
	var extra := clampf(seconds+0.06-float(active.duration),0.0,2.5)
	active.hold = maxf(extra,active.get("hold",0.0))

func advance(delta: float) -> bool:
	if kind() == Kind.DEAL and elapsed < SORT_START and elapsed + delta >= SORT_START:
		get_parent().queue_redraw()
	if kind() == Kind.MELD and (queue[0].has("claim") or queue[0].has("old_groups")):
		get_parent().queue_redraw()
	return super(delta)

func paint_tiles(canvas: CanvasItem, hide_own_melds := false) -> void:
	var slots: Array[Rect2] = []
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
					var back := Layout.back_slot(seat,i,count)
					if Art.Phone.active:
						slots.append(back)
					else:
						Art.back(canvas,back)
				else:
					Art.public_face(canvas, Layout.revealed_slot(seat,i,count), faces[i], hovered_face)
			if not slots.is_empty():
				Art.static_tiles(canvas,slots)
				slots.clear()
		var groups: Array = shown.melds[owner]
		for i in range(groups.size()):
			if seat == 0 and hide_own_melds:
				break
			if kind() == Kind.MELD and seat == queue[0].seat and i == queue[0].index:
				continue
			var slot := Layout.meld_slot(seat,groups,i)
			if kind() == Kind.MELD and seat == queue[0].seat and queue[0].has("old_groups"):
				var old := Layout.meld_slot(seat,queue[0].old_groups,i)
				slot.position = old.position.lerp(slot.position,smoothstep(0.12,Meld.LAND,elapsed/queue[0].duration))
			Art.meld_faces(canvas,slot.position,slot.size,groups[i].tiles,groups[i].kind=="concealed",hovered_face)
		var river: Array = shown.rivers[owner]
		var guarded := PackedInt32Array(shown.guarded[owner]) if shown.has("guarded") else PackedInt32Array()
		var settled := river.size()
		if kind() == Kind.DISCARD and owner == int(shown.last_river_seat):
			settled -= 1 if queue[0].companion.is_empty() else 2
		var sliding: bool = kind() == Kind.MELD and queue[0].has("claim") and queue[0].claim.seat == seat
		if Art.Phone.active and guarded.is_empty() and not sliding:
			for i in range(settled):
				slots.append(Layout.river_slot(seat,i,river.size()))
			Art.static_tiles(canvas,slots,river,hovered_face)
			slots.clear()
			continue
		for i in range(settled):
			var rect := Layout.river_slot(seat,i,river.size())
			if sliding:
				var source: Dictionary = queue[0].claim
				var old := Layout.river_slot(seat,i if i < source.index else i + 1,source.count)
				var slide := smoothstep(0.25,Meld.LAND,elapsed / queue[0].duration)
				rect = Rect2(old.position.lerp(rect.position,slide),old.size.lerp(rect.size,slide))
			if guarded.has(i):
				canvas.draw_set_transform(rect.get_center(),-PI/2)
				var extent := rect.size*minf(1.0,rect.size.x/rect.size.y)
				var sideways := Rect2(-extent/2,extent)
				Art.public_face(canvas,sideways,river[i],hovered_face)
				canvas.draw_rect(sideways,Ink.GOLD,false,1.5,true)
				canvas.draw_set_transform(Vector2.ZERO)
			else:
				Art.public_face(canvas,rect,river[i],hovered_face)
