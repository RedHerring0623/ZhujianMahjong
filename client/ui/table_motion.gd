extends Node2D

const Ink = preload("res://ui/ink.gd")
const Choice = preload("res://ui/augment_choice.gd")
const Art = preload("res://ui/art.gd")
const Effects = preload("res://ui/table_effects.gd")
const Meld = preload("res://ui/meld_motion.gd")
const MELD_CLACK := preload("res://assets/audio/pung_land.wav")
const DRUM := preload("res://assets/audio/drum.wav")
const Pandora = preload("res://ui/pandora_motion.gd")
const Layout = preload("res://ui/table_layout.gd")
const Augments = preload("res://game/augments.gd")
const Portrait = preload("res://ui/character_art.gd")
const Cue = preload("res://ui/character_cue.gd")

enum Kind { IDLE, DEAL, DRAW, DISCARD, MELD, AUGMENT, TECHNIQUE }
const DEAL_STEP := 0.078
const DEAL_FLIGHT := 0.26
const SORT_START := 1.44
const SORT_TIME := 0.50

const THROW_DURATION := 0.49
const CONTACT := 0.86
const LAND_TIME := THROW_DURATION * CONTACT
# Leave a short reading beat on the settled tile before either mode advances.
const DISCARD_HOLD := 0.22
const OPPONENT_DRAW_HOLD := 0.18
const SLIDE_SOUND := preload("res://assets/audio/tile_slide.wav")
const LAND_SOUND := preload("res://assets/audio/tile_land.wav")

var bench_flips := {}
var landing: AudioStreamPlayer
var queue: Array[Dictionary] = []
var elapsed := 0.0
var marker_layer := Node2D.new()
var marker := Rect2():
	set(value):
		marker = value
		marker_layer.queue_redraw()
var marker_angle := 0.0
var wildcard := -1
var hovered_face := -1
var font: Font
var brush := SystemFont.new()

func _ready() -> void:
	brush.font_names = PackedStringArray(Ink.BRUSH_FONTS)
	marker_layer.draw.connect(_draw_marker)
	visibility_changed.connect(func(): marker_layer.visible = visible)
	if DisplayServer.get_name() == "headless":
		return
	landing = AudioStreamPlayer.new()
	landing.stream = LAND_SOUND
	landing.volume_db = -7
	add_child(landing)

func kind() -> Kind:
	return Kind.IDLE if queue.is_empty() else queue[0].kind

func reset() -> void:
	if landing:
		landing.stop()
	bench_flips.clear()
	queue.clear()
	elapsed = 0
	marker = Rect2()
	queue_redraw()

func deal(tiles: Array, dealer: int, locks: PackedByteArray, revealed := {}, deal_wildcard := wildcard) -> void:
	# Assign each physical copy a destination, preserving the order of equal faces.
	var indices := range(tiles.size())
	indices.sort_custom(func(a: int, b: int):
		var left: int = -1 if tiles[a] == deal_wildcard else tiles[a]
		var right: int = -1 if tiles[b] == deal_wildcard else tiles[b]
		return a < b if left == right else left < right)
	var slots := range(tiles.size())
	for i in range(indices.size()):
		slots[indices[i]] = i
	queue.append({"kind": Kind.DEAL, "duration": SORT_START + SORT_TIME, "dealer": dealer,
		"tiles": tiles, "slots": slots, "locks": locks, "revealed": revealed})

func draw_tiles(seat: int, values: Array, count: int, indices: Array, right_count: int, locks: PackedByteArray) -> void:
	queue.append({"kind": Kind.DRAW, "duration": 0.57 if seat == 0 else 0.32, "seat": seat, "hold": OPPONENT_DRAW_HOLD if seat != 0 else 0.0,
		"values": values, "count": count, "indices": indices, "right_count": right_count, "locks": locks})

func discard(tile: int, source: Rect2, target: Rect2, from_player: bool, locked: bool, companion := {}) -> void:
	queue.append({"kind": Kind.DISCARD, "duration": THROW_DURATION, "hold": DISCARD_HOLD, "tile": tile, "source": source,
		"target": target, "from_player": from_player, "locked": locked, "companion": companion})

func show_meld(seat: int, index: int, caption: String, meld: Dictionary, slot: Rect2) -> void:
	queue.append({"kind": Kind.MELD, "duration": 0.85, "caption": caption,
		"seat": seat, "index": index, "slot": slot, "meld_kind": meld.kind,
		"tiles": meld.tiles.duplicate(), "concealed": meld.kind == "concealed"})

func show_augment(id: int, caption: String, before: Array, after: Array) -> void:
	if Augments.has(id,"bench") and after.is_empty() and caption.ends_with("备战席 · 轮转"):
		var full_title: String = Augments.CARDS[id].title + " · 轮转"
		if not caption.ends_with(full_title):
			caption = caption.trim_suffix("备战席 · 轮转") + full_title
	queue.append({"kind": Kind.AUGMENT, "duration": 1.35, "id": id, "caption": caption,
		"before": before.duplicate(), "after": after.duplicate(),"bench":Augments.has(id,"bench") and (caption.is_empty() or caption.ends_with(" · 轮转"))})

func show_technique(hero: int, skill: String, caption: String, before: Array, after: Array, public_faces: Array) -> void:
	var faces := before+after if not after.is_empty() else public_faces.duplicate()
	queue.append({"kind":Kind.TECHNIQUE,"duration":0.84,"hero":hero,"skill":skill,"caption":caption,"faces":faces,"edit":not before.is_empty()})

func _play(clip: AudioStream, pitch := 1.0, gain := -7.0) -> void:
	landing.stream = clip
	landing.pitch_scale = pitch
	landing.volume_db = gain
	landing.play()

func _sound_cues(event: Dictionary, end: float) -> void:
	# Use the visible event clock. Skipping or resuming a replay never queues
	# a burst of missed tile sounds or discloses a hidden player's choices.
	match event.kind:
		Kind.DEAL:
			var first_land := DEAL_FLIGHT + posmod(-int(event.dealer),4)*DEAL_STEP*0.25
			var index := floori((end-first_land)/DEAL_STEP)
			if index >= 0 and index < event.tiles.size() and elapsed < first_land+index*DEAL_STEP:
				_play(LAND_SOUND,0.95+0.04*((index*3)%7),-18.0)
		Kind.DISCARD:
			var own: bool = event.get("own_discard",false)
			if elapsed < LAND_TIME and end >= LAND_TIME:
				_play(LAND_SOUND,1.0,-4.0 if own else -7.0)
			elif own and elapsed == 0.0 and end > 0.0:
				_play(SLIDE_SOUND)
		Kind.MELD:
			var join_time: float = event.duration * Meld.LAND
			if elapsed < join_time and end >= join_time:
				var style: String = event.meld_kind
				_play(LAND_SOUND if style == "chow" else MELD_CLACK,1.12 if style == "chow" else (1.0 if style == "pung" else 0.81))
		Kind.AUGMENT,Kind.TECHNIQUE:
			if elapsed < 0.14 and end >= 0.14:
				if event.get("skill")=="predict_suit" and event.get("resolved",false):
					# The voice channel sequences the glass bell before a hit.
					return
				if event.get("skill")=="show_chow":
					_play(DRUM,1.15 if event.faces.is_empty() else 1.0,-5.0)
				else:
					_play(Ink.CHOICE_CUE,0.75,-10.0)

# Finish at most one event per frame so the table can swap in its settled tiles.
func advance(delta: float) -> bool:
	if not queue.is_empty():
		var end_time: float = queue[0].duration + queue[0].get("hold",0.0)
		# A slow frame can finish an in-flight throw and cross the impact.
		# Only a step large enough to skip the entire throw should mute it.
		var skipped := delta >= end_time if kind() == Kind.DISCARD else elapsed+delta >= end_time
		if landing != null and is_visible_in_tree() and not skipped:
			_sound_cues(queue[0],elapsed+delta)
		elapsed += delta
		queue_redraw()
		if kind() == Kind.DISCARD and elapsed >= LAND_TIME:
			marker = discard_landing()
		if elapsed >= end_time:
			queue.pop_front()
			elapsed = 0
			return true
	if marker.has_area():
		marker_angle = fmod(marker_angle + delta * 4.4, TAU)
		marker_layer.queue_redraw()
	return false

func discard_landing() -> Rect2:
	var event := queue[0]
	return event.target if event.companion.is_empty() else event.companion.target

func _draw() -> void:
	if queue.is_empty():
		return
	self_modulate = Color.WHITE
	var event := queue[0]
	var t := clampf(elapsed / event.duration, 0, 1)
	match kind():
		Kind.DEAL: _draw_deal(event)
		Kind.DRAW: _draw_pickup(event, t)
		Kind.DISCARD:
			_draw_throw(event, t)
			if not event.companion.is_empty():
				_draw_throw(event.companion, t)
		Kind.MELD: _draw_group(event, t)
		Kind.AUGMENT: _draw_augment(event, t)
		Kind.TECHNIQUE: _draw_technique(event,t)

func _draw_technique(event: Dictionary, t: float) -> void:
	var alpha := smoothstep(0.0,0.18,t)*(1.0-smoothstep(0.78,1.0,t))
	self_modulate = Color(Color.WHITE,alpha)
	if event.hero:
		Cue.paint(self,font,brush,event,t)
		return
	var y := 326.0+16.0*(1.0-smoothstep(0,0.3,t))-10*smoothstep(0.78,1,t)
	var area := Rect2(587,y,266,98)
	if event.skill=="river_complement":
		var reach := 97.0*smoothstep(0,0.35,t)
		for side in [-1,1]:
			var start := area.get_center()+Vector2(side*(133+reach),0)
			for strand in [-1,1]:
				var points := PackedVector2Array()
				for i in 23:
					var f := i/22.0
					points.append(start+Vector2(-side*f*reach,strand*14*sin(1.8*PI*f)*f))
				draw_polyline(points,Ink.GOLD if strand>0 else Ink.JADE,1.6,true)
			Ink.diamond(self,start,4,Ink.GOLD)
	Ink.panel(self,area,Color("#082629fc"),Ink.GOLD)
	var left := area.position.x+14
	var center := (left+area.end.x-12)/2
	var count: int = event.faces.size()
	Portrait.line(self,font,Rect2(left,y+6,area.end.x-left-12,38 if count else 84),event.caption,27 if count else 32,Ink.PAPER,true)
	for i in count:
		var x := center+(i-(count-1)*0.5)*(69 if event.edit else 39)
		# Both public signs turn over on the same frame, in sorted order.
		var width := 34.0
		if event.skill=="predict_wait" and count==2:
			width *= maxf(0.05,smoothstep(0.04,0.27,t))
		Art.face(self,Rect2(x-width/2,y+42,width,44),int(event.faces[i]))
	if event.skill=="predict_wait" and count==1:
		var stamp := Rect2(center+23,y+48,34,34).grow(9*(1.0-smoothstep(0.08,0.28,t)))
		Art.box(self,stamp,Ink.CINNABAR,3,Ink.PAPER)
		Art.centered(self,font,stamp,"中",23,Ink.PAPER)
	if event.edit:
		Art.centered(self,font,Rect2(center-17,y+43,34,41),"→",23,Ink.GOLD)

func _draw_augment(event: Dictionary, t: float) -> void:
	var ink: Color = Augments.CARDS[event.id].color
	var count: int = event.after.size()
	if event.get("bench",false) and count > 0:
		Pandora.paint(self,font,bench_flips,wildcard,t,event.id)
		return
	# Only animate information recorded for this viewer. Other seats can get a
	# caption without any tiles, even when the same effect changes our own hand.
	var width := maxf(Layout.augment_tray(count).size.x,font.get_string_size(event.caption,HORIZONTAL_ALIGNMENT_LEFT,-1,22).x+56)
	var h := Layout.augment_tray(count).size.y if count > 0 else 105.0
	var box := Rect2(720-width/2+0.75*(h-20),368-h/2,width,h)
	var offset := 1.0-smoothstep(0,0.18,t)
	var fade := smoothstep(0.86,1,t)
	var shift := Vector2(0,offset*26-fade*14)
	var alpha := (1.0-offset)*(1.0-fade)
	self_modulate = Color(Color.WHITE,alpha)
	var label_height := 56.0 if count > 0 else h
	var image := Rect2(box.position+shift+Vector2(-1.5*h+40,10),Vector2(1.5*(h-20),h-20))
	var panel := Rect2(box.position+shift,box.size).grow_side(SIDE_LEFT,image.size.x)
	Ink.panel(self,panel,Color(Ink.INK,0.98),ink)
	Choice.paint_scene(self,event.id,image,t*12)
	draw_rect(image,Color(ink,0.87),false,1.4)
	Art.centered(self,font,Rect2(box.position+shift,Vector2(width,label_height)),event.caption,22,ink)
	for i in range(18):
		var pos := Vector2(image.position.x+image.size.x*(0.5+0.42*sin(i*97)),image.end.y-image.size.y*fposmod(i*0.68+t,1.0))
		Ink.diamond(self,pos,2,Color(Ink.PAPER,alpha*0.82))
	var rise: bool = Augments.trait_for(event.id,"give_tiles").get("animation","") == "rise"
	var exchange := Augments.has(event.id,"final_exchange")
	for i in range(count):
		var u := clampf((t - 0.18 * i / maxi(1,count - 1)) / 0.70, 0, 1)
		var slot := Layout.augment_slot(i,count)
		var target := slot.get_center()+shift+Vector2(image.size.x/2,0)
		var tile: int = event.after[i]
		var size := slot.size
		if rise:
			target.y -= sin(u * PI) * 14
			size *= 0.62 + 0.38 * u
		elif exchange:
			target = Layout.WALL.lerp(target, ease(u, 0.38))
		var face := Rect2(target - size / 2, size)
		var flip := 1.0
		if not event.before.is_empty() and not rise and not exchange:
			flip = 0.5+absf(u-0.5)
			if u < 0.5:
				tile = event.before[i]
		Art.turn_tile(self,face,tile,flip)
		if tile == wildcard and flip > 0.91:
			Art.wildcard_corner(self, font, face)
		if Augments.SUITS.has(event.id) and flip > 0.91:
			Art.lock_badge(self, font, face)

func _draw_marker() -> void:
	if not marker.has_area():
		return
	# A bright rim and a dark keyline stay visible on both felt and ivory.
	var rim := marker.grow(1.0)
	marker_layer.draw_rect(rim, Color("#60431e"), false, 3.0)
	marker_layer.draw_rect(rim, Color("#ffc25a").lerp(Color("#fff0ad"), 0.5 + 0.5 * sin(marker_angle)), false, 1.8)
	# The latest discard always has an empty slot to its right (or ends the row).
	var tip := Vector2(rim.end.x + 2, rim.get_center().y)
	var wedge := PackedVector2Array([tip, tip + Vector2(9,-6), tip + Vector2(9,6)])
	marker_layer.draw_colored_polygon(wedge, Color("#ffe09a"))
	marker_layer.draw_polyline(PackedVector2Array([wedge[0],wedge[1],wedge[2],wedge[0]]), Color("#684921"), 1, true)

func _draw_deal(event: Dictionary) -> void:
	for seat in range(4):
		for i in range(event.tiles.size()):
			var start := (i + posmod(seat - int(event.dealer), 4) * 0.25) * DEAL_STEP
			if elapsed <= start:
				break
			var count: int = event.tiles.size()
			var slot := Layout.hand_slot(i, count) if seat == 0 else Layout.back_slot(seat, i, count)
			if event.revealed.has(seat):
				slot = Layout.revealed_slot(seat, i, count)
			var slide := clampf((elapsed - start) / DEAL_FLIGHT, 0, 1)
			var center := Layout.WALL.lerp(slot.get_center(), ease(slide, 0.42))
			var size := Vector2(18, 25).lerp(slot.size, slide)
			if seat == 0:
				var order := smoothstep(SORT_START, SORT_START + SORT_TIME, elapsed)
				center = center.lerp(Layout.hand_slot(event.slots[i], count).get_center(), order)
				center.y -= sin(order * PI) * (12 + 4 * (i % 3))
				_paint(center, size, event.tiles[i], smoothstep(0.12, 0.86, slide), event.locks[i] != 0)
			elif event.revealed.has(seat):
				_paint(center, size, event.revealed[seat][i], slide, false)
			else:
				Art.back(self, Rect2(center - size / 2, size))

func _draw_pickup(event: Dictionary, t: float) -> void:
	var count: int = event.count
	var indices: Array = event.indices
	if event.seat == 0:
		var old_index := 0
		for i in range(count):
			if indices.has(i):
				continue
			var old := Layout.hand_slot(old_index, count - indices.size())
			var slot := Layout.hand_slot(i, count, event.right_count)
			_paint(old.get_center().lerp(slot.get_center(), smoothstep(0.18, 0.84, t)),
				slot.size, event.values[i], 1, event.locks[i] != 0)
			old_index += 1
	for i in range(indices.size()):
		var index: int = indices[i]
		var target: Rect2
		if event.seat == 0:
			target = Layout.hand_slot(index, count, event.right_count)
		elif event.values.is_empty():
			target = Layout.back_slot(event.seat, index, count)
		else:
			target = Layout.revealed_slot(event.seat, index, count)
		var start := Layout.WALL + Vector2((i - (indices.size() - 1) * 0.5) * 36, 0)
		var height := 54.0 if event.seat == 0 else 18.0
		var center := Effects.arc(start,target.get_center(),t,height)
		Effects.trail(self,start,target.get_center(),t,height,Effects.MINT)
		var size := Vector2(35,49).lerp(target.size,ease(t,0.5))
		draw_set_transform(center,-0.13*sin(t*PI))
		if event.values.is_empty():
			Art.turn_tile(self,Rect2(-size/2,size),-1,0)
		else:
			_paint(Vector2.ZERO,size,event.values[index],smoothstep(0.14,0.68,t),event.seat == 0 and event.locks[index] != 0)
		draw_set_transform(Vector2.ZERO)

func _draw_throw(event: Dictionary, t: float) -> void:
	var source: Rect2 = event.source
	var target: Rect2 = event.target
	var flight := clampf(t / CONTACT, 0, 1)
	var travel := smoothstep(0, 1, flight)
	var lift := sin(flight * PI)
	var ground := source.get_center().lerp(target.get_center(), travel)
	var center := Effects.arc(source.get_center(),target.get_center(),flight,43)
	var size := source.size.lerp(target.size, travel) + Vector2(10, 13) * lift
	var time := elapsed/THROW_DURATION
	Effects.trail(self,source.get_center(),target.get_center(),time/CONTACT,43,Effects.GOLD)
	var landing_time := (time-CONTACT)*THROW_DURATION
	Effects.impact(self,target.get_center(),landing_time/0.28,Effects.GOLD)
	if landing_time > 0:
		center.y -= 2.8*sin(PI*minf(1,landing_time/0.093))
	if flight < 1:
		var footprint := size * Vector2(0.88, 0.74)
		var shadow := Rect2(ground - footprint / 2 + Vector2(4 * lift, 4), footprint)
		Art.box(self, shadow.grow(2 * lift), Color(0.02,0.06,0.05,0.10 * lift), 6)
		Art.box(self, shadow, Color(0.02,0.06,0.05,0.27 - 0.12 * lift), 5)
	var flip := 1.0 if event.from_player else smoothstep(0, 0.36, t)
	var tilt := -0.13 if target.position.x < source.position.x else 0.13
	draw_set_transform(center,tilt*lift)
	_paint(Vector2.ZERO,size,event.tile,flip,event.locked,false)
	draw_set_transform(Vector2.ZERO)

func _paint(center: Vector2, size: Vector2, tile: int, flip: float, locked: bool, mark_wild := true) -> void:
	var rect := Rect2(center - size / 2, size)
	Art.turn_tile(self,rect,tile,flip,false,flip >= 1.0)
	if flip > 0.91:
		if mark_wild and tile == wildcard:
			Art.wildcard_corner(self, font, rect)
		if locked:
			Art.lock_badge(self, font, rect)

func _draw_group(event: Dictionary, t: float) -> void:
	if event.has("claim") or event.meld_kind in ["added","concealed"]:
		Effects.call_meld(self,font,event.meld_kind,event.seat,t)
	if event.meld_kind in ["added","concealed"]:
		Meld.paint_own_kong(self,event,t)
		return
	if event.has("claim"):
		Meld.paint_claim(self,event,t)
		return
	var lift := 9 * (1 - smoothstep(0, 0.18, t))
	var width: float = 42.0 * event.tiles.size() - 1
	var top := Vector2(720 - width / 2, 358 + lift)
	var opacity := 1 - smoothstep(0.63, 0.82, t)
	if opacity > 0:
		var gold := Color(Art.GOLD, opacity)
		Art.box(self, Rect2(top - Vector2(16,38), Vector2(width + 32, 110)), Color(Color("#14392f"), opacity), 12, gold)
		Art.centered(self, font, Rect2(top - Vector2(16,36), Vector2(width + 32,32)), event.caption, 19, gold)
	var travel := smoothstep(0.67, 1, t)
	var slot: Rect2 = event.slot
	Art.meld_faces(self, top.lerp(slot.position, travel), Vector2(41,57).lerp(slot.size, travel), event.tiles, event.concealed, hovered_face)
