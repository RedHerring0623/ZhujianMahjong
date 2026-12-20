extends Control

signal completed

const Round = preload("res://game/round.gd")
const Tiles = preload("res://game/tiles.gd")
const Art = preload("res://ui/art.gd")
const Ink = preload("res://ui/ink.gd")
const Scenery = preload("res://ui/table_scenery.gd")
const Phone = preload("res://ui/phone.gd")
const SEATS := ["你", "右家", "对家", "左家"]
const PAPER := Color("#f3eddc")
const PANEL := Color("#0a2429ed")
const FADE := 0.28
const WinSweep = preload("res://ui/win_sweep.gd")
const FanCinematic = preload("res://ui/fan_cinematic.gd")
const LimitOpening = preload("res://ui/limit_opening.gd")
const WinOpening = preload("res://ui/win_opening.gd")
const FEATURE_TIME := FanCinematic.Shorts.TIME
const FAN_STEP := 1.12
const FAN_FLY := 0.76
const FAN_LAND := 1.02
const POP_CENTER := Vector2(1183,506)

var viewer_seat := 0
var seat_titles := SEATS.duplicate()
var game: Round
var font: Font
var heading: Font
var elapsed := 0.0
var duration := 0.0
var reveals := []
var names: Array = []
var amounts := {}
var fan_slots: Array[Control] = []
var brush := SystemFont.new()
var intro: WinOpening
var opening_fans := PackedStringArray()
var first_fan := WinSweep.DURATION + 0.18
var feature: FanCinematic
var fan_starts := PackedFloat64Array()
var pop: Node2D
var active_fan := -1
var total_at := 0.0
var payment_visible := false
var account_text := ""
var fan_scroll: ScrollContainer

static func next_button() -> Rect2:
	return Rect2(1120+Phone.extra,788,264,79) if Phone.active else Rect2(1158,812,200,50)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if game.winner >= 0:
		brush.font_names = PackedStringArray(["KaiTi", "STKaiti", "Kaiti SC", "Noto Serif CJK SC"])
		brush.fallbacks = [heading]
		for key in LimitOpening.FILMS:
			if game.winning_score.details.has(key):
				opening_fans.append(key)
		if opening_fans.is_empty():
			intro = WinSweep.new()
		else:
			var limit := LimitOpening.new()
			limit.patterns = opening_fans
			limit.viewer_seat = viewer_seat
			intro = limit
			first_fan = limit.end_time() + 0.18
		_prepare_tiles()
		_prepare_fans()
		intro.game = game
		intro.winner_title = seat_titles[game.winner]
		intro.font = font
		intro.brush = brush
		add_child(intro)
		total_at = fan_starts[-1] + 0.18
		_stage(total_at, Vector2(1007,399), _draw_total)
	duration = total_at + FADE

func show_payment() -> void:
	if not finished() or payment_visible:
		return
	payment_visible = true
	for child in get_children():
		child.hide()
	var layer := Node2D.new()
	layer.position = Vector2(80,255)
	add_child(layer)
	layer.draw.connect(_draw_payment.bind(layer))
	queue_redraw()

func _stage(at: float, pos: Vector2, paint: Callable, parent: Node = self) -> void:
	var layer := Node2D.new()
	layer.visible = false
	parent.add_child(layer)
	layer.draw.connect(paint.bind(layer))
	reveals.append({"at":at, "pos":pos, "layer":layer})

func advance(delta: float) -> void:
	# The guide can cover the result while new room snapshots are arriving.
	if not is_visible_in_tree() or finished():
		return
	elapsed = minf(duration, elapsed + delta)
	if intro and intro.visible:
		intro.seek(elapsed)
	if fan_scroll:
		fan_scroll.visible = elapsed >= first_fan
		_animate_fan()
	for item in reveals:
		var layer: Node2D = item.layer
		if elapsed < item.at or (layer.visible and layer.modulate.a == 1.0):
			continue
		var t := smoothstep(0.0, FADE, elapsed - item.at)
		layer.visible = true
		layer.position = item.pos + Vector2(0, (1 - t) * 11)
		layer.modulate.a = t
	if finished():
		completed.emit()

func finished() -> bool:
	return elapsed >= duration

func finish() -> void:
	advance(duration)

# Keep the selected division where available, displaying physical jokers in their
# assigned positions. One winning copy is removed from the concealed groups.
func _hand_groups() -> Array:
	var remaining: Array = game.hands[game.winner].duplicate()
	remaining.erase(game.winning_tile)
	var score := game.winning_score
	if not score.has("groups"):
		remaining.sort_custom(func(a: int, b: int):
			return (-1 if a == game.wildcard else a) < (-1 if b == game.wildcard else b))
		return [remaining]
	var win_as: int = score.win_as
	var removed := false
	var groups := []
	for group in score.groups.slice(game.melds[game.winner].size()):
		var physical := []
		for value in group:
			var face := int(value)
			if not removed and face == win_as:
				removed = true
				continue
			var tile: int = face if remaining.has(face) else game.wildcard
			physical.append(tile)
			remaining.erase(tile)
		if not physical.is_empty():
			groups.append(physical)
	return groups

func _prepare_tiles() -> void:
	var hand := _hand_groups()
	var hand_count: int = game.hands[game.winner].size() - 1
	var meld_x := maxf(275, 112 + hand_count * 50 + (hand.size() - 1) * 8 + 56)
	var meld_groups := []
	for meld in game.melds[game.winner]:
		meld_groups.append(meld.tiles)
	_stage(0.0, Vector2(112,206), _draw_tiles.bind("手牌", hand, true))
	_stage(0.14, Vector2(meld_x,206), _draw_tiles.bind("副露", meld_groups, false))
	_stage(0.28, Vector2(1190,206), _draw_tiles.bind("和牌张", [[game.winning_tile]], true))
	var assigned := PackedStringArray()
	for face in game.winning_score.substitutions:
		assigned.append(Tiles.title(face))
	if not assigned.is_empty():
		var note := "癞子%s作%s" % [Tiles.title(game.wildcard), "、".join(assigned)]
		if game.winning_tile == game.wildcard and game.winning_score.has("win_as"):
			note += "　·　和牌张作" + Tiles.title(game.winning_score.win_as)
		_stage(0.35, Vector2(112,345), _draw_note.bind(note))

func _draw_tiles(layer: Node2D, title: String, groups: Array, wild: bool) -> void:
	Art.label(layer,font,Vector2.ZERO,title,26 if Phone.active else 20,Art.GOLD)
	var x := 0.0
	for group in groups:
		for face in group:
			var rect := Rect2(x,20,48,68)
			Art.face(layer, rect, face)
			if wild and face == game.wildcard:
				Art.wildcard_corner(layer, font, rect)
			x += 50
		x += 8
	if groups.is_empty():
		Art.label(layer, font, Vector2(0,63), "无副露", 21, Art.DIM)

func _draw_note(layer: Node2D, note: String) -> void:
	Art.label(layer,font,Vector2.ZERO,note,24 if Phone.active else 17,Art.DIM)

func _prepare_fans() -> void:
	amounts = game.winning_score.details.duplicate()
	amounts.merge(game.winning_score.get("included", {}))
	names = amounts.keys()
	names.sort_custom(func(a: String, b: String):
		return a < b if amounts[a] == amounts[b] else amounts[a] > amounts[b])
	_stage(first_fan, Vector2(80,399), _draw_fan_panel)
	fan_scroll = ScrollContainer.new()
	fan_scroll.position = Vector2(104,461)
	fan_scroll.size = Vector2(865,205 if Phone.active else 134)
	fan_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	fan_scroll.hide()
	add_child(fan_scroll)
	var grid := GridContainer.new()
	grid.columns = 2 if Phone.active else 3
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 4)
	fan_scroll.add_child(grid)
	feature = FanCinematic.new()
	feature.font = font
	feature.brush = brush
	feature.hide()
	add_child(feature)
	var at := first_fan
	for i in range(names.size()):
		fan_starts.append(at)
		if has_feature(names[i]):
			at += FEATURE_TIME
		var slot := Control.new()
		slot.custom_minimum_size = Vector2(412,59) if Phone.active else Vector2(269,41)
		slot.mouse_filter = Control.MOUSE_FILTER_PASS
		grid.add_child(slot)
		fan_slots.append(slot)
		_stage(at + FAN_LAND - 0.09, Vector2.ZERO, _draw_fan.bind(names[i]), slot)
		at += FAN_STEP
	fan_starts.append(at)
	pop = Node2D.new()
	pop.hide()
	pop.z_index = 1
	add_child(pop)
	pop.draw.connect(_draw_pop)

func has_feature(key: String) -> bool:
	return game.winning_score.details.has(key) and not opening_fans.has(key) and FanCinematic.SCENES.has(key)

func _animate_fan() -> void:
	var index := fan_starts.bsearch(elapsed,false) - 1
	var age := 0.0
	if index >= 0 and index < names.size():
		age = elapsed - fan_starts[index]
		var key: String = names[index]
		if has_feature(key):
			if age < FEATURE_TIME:
				pop.hide()
				if active_fan != index:
					active_fan = index
					fan_scroll.ensure_control_visible(fan_slots[index])
				feature.play_at(key,amounts[key],age / FEATURE_TIME)
				return
			age -= FEATURE_TIME
	feature.hide()
	if index < 0 or index >= names.size() or age >= FAN_LAND:
		active_fan = -1
		pop.hide()
		return
	if active_fan != index or not pop.visible:
		active_fan = index
		fan_scroll.ensure_control_visible(fan_slots[index])
		pop.queue_redraw()
	var entry := clampf(age / 0.30, 0, 1)
	var bounce: float = Tween.interpolate_value(0.56, 0.44, entry, 1.0, Tween.TRANS_BACK, Tween.EASE_OUT)
	var travel := smoothstep(FAN_FLY, FAN_LAND, age)
	var destination := get_global_transform().affine_inverse()*fan_slots[index].get_global_rect().get_center()
	pop.position = POP_CENTER.lerp(destination, travel) + Vector2(0, (1-entry)*23 - sin(travel*PI)*18)
	pop.scale = Vector2.ONE * lerpf(bounce, 0.45, travel)
	pop.modulate.a = smoothstep(0,0.10,age) * (1 - smoothstep(0.60,1.0,travel))
	pop.show()

func _display_name(key: String) -> String:
	return "对对胡" if key == "碰碰和" else key

func _fan_value(key: String) -> String:
	var value := "%d 番" % amounts[key]
	return value if game.winning_score.details.has(key) else value + " · 已包含"

func _draw_pop() -> void:
	if active_fan < 0:
		return
	var key: String = names[active_fan]
	Ink.panel(pop,Rect2(-157,-78,314,156),Ink.INK,Ink.GOLD)
	Art.centered(pop, heading, Rect2(-150,-57,300,69), _display_name(key), 43, PAPER)
	Art.centered(pop, font, Rect2(-150,20,300,39), _fan_value(key), 23, Art.GOLD)

func _draw_fan_panel(layer: Node2D) -> void:
	Ink.panel(layer,Rect2(0,0,910,290 if Phone.active else 217),PANEL)
	Art.label(layer,heading,Vector2(25,43),"番型明细",30 if Phone.active else 25,PAPER)
	if not game.winning_score.get("included", {}).is_empty():
		Art.label(layer,font,Vector2(395,39),"已包含的番型不重复加番",22 if Phone.active else 16,Art.DIM,488,HORIZONTAL_ALIGNMENT_RIGHT)

func _draw_fan(layer: Node2D, key: String) -> void:
	var ink := Art.GOLD if game.winning_score.details.has(key) else Art.DIM
	if Phone.active:
		Art.label(layer,font,Vector2(7,40),_display_name(key),26,PAPER,216)
		Art.label(layer,font,Vector2(225,40),_fan_value(key),23,ink,181,HORIZONTAL_ALIGNMENT_RIGHT)
		layer.draw_line(Vector2(6,56),Vector2(406,56),Art.LINE,1)
		return
	Art.label(layer, font, Vector2(7,27), _display_name(key), 19, PAPER)
	Art.label(layer, font, Vector2(127,27), _fan_value(key), 17, ink, 134, HORIZONTAL_ALIGNMENT_RIGHT)
	layer.draw_line(Vector2(6,39), Vector2(261,39), Art.LINE, 1)

func _draw_total(layer: Node2D) -> void:
	var h := 290 if Phone.active else 217
	Ink.panel(layer,Rect2(0,0,353,h),Color("#112e30ef"),Ink.GOLD)
	Ink.rule(layer,Vector2(176,h-35),117,Ink.LINE)
	Art.label(layer,heading,Vector2(28,45),"总番数",30 if Phone.active else 26,PAPER)
	Art.centered(layer,heading,Rect2(10,61,333,h-93),"%d 番" % game.winning_score.fan,58,Art.GOLD)

func _draw_payment(layer: Node2D) -> void:
	var note := game.payment if game.winner >= 0 else "流局 · 四家各计 0 分"
	Art.centered(layer,font,Rect2(0,-68,1280,42),note,27 if Phone.active else 22,Ink.PAPER)
	for seat in range(4):
		var x := seat*325.0
		var change: int = game.scores[seat] - game.opening_scores[seat]
		var value := "+%d" % change if change > 0 else str(change)
		var winner := seat == game.winner
		var wind: String = Tiles.WINDS[posmod(seat-game.dealer,4)]
		var ink := Ink.GOLD if winner else Art.DIM
		Ink.panel(layer,Rect2(x,0,305,325),Color("#28241df5") if winner else PANEL,ink)
		layer.draw_circle(Vector2(x+152,55),28,Ink.CINNABAR if winner else Ink.INK,true,-1,true)
		layer.draw_circle(Vector2(x+152,55),28,ink,false,1.5,true)
		Art.centered(layer,heading,Rect2(x,23,305,64),wind,35,Ink.PAPER)
		Art.centered(layer,font,Rect2(x+10,95,285,37),seat_titles[seat],28 if Phone.active else 23,Ink.PAPER)
		Ink.rule(layer,Vector2(x+152,145),117,Color(ink,0.6))
		Art.centered(layer,heading,Rect2(x,158,305,78),value,56,Ink.GOLD if change > 0 else PAPER)
		Art.centered(layer,font,Rect2(x,252,305,40),"本桌累计 %d 分" % game.scores[seat],25 if Phone.active else 19,Art.DIM)

func _draw() -> void:
	draw_texture_rect(Scenery.background(),Phone.screen,false,Color(0.64,0.83,0.93))
	draw_rect(Phone.screen,Color("#00152651"))
	Ink.stroke(self,Rect2(34,12,331,62))
	Ink.rule(self,Vector2(720,752),290,Ink.LINE)
	Art.label(self,font,Vector2(82,56),"%s风圈　/　第 %02d 局" % [Tiles.WINDS[game.round_wind()],game.number],26 if Phone.active else 20,Art.GOLD)
	if payment_visible:
		Art.label(self, heading, Vector2(80,120), "本局分数结算", 42, PAPER)
		Art.centered(self,font,Rect2(80,625,1280,62),account_text,31 if Phone.active else 26,Ink.GOLD)
		return
	var title := "牌墙摸尽 · 流局"
	if game.winner >= 0:
		title = seat_titles[game.winner] + "胡牌了"
		var method := "自摸"
		if game.winner != game.turn:
			method = ("抢杠胡 · " + seat_titles[game.turn] + "补杠") if game.rob_kong else ("点胡 · " + seat_titles[game.turn] + "打出")
		Art.label(self,font,Vector2(700,120),method,26 if Phone.active else 20,Art.GOLD,658,HORIZONTAL_ALIGNMENT_RIGHT)
		Ink.panel(self,Rect2(80,151,1280,223),PANEL)
		draw_line(Vector2(1155,180), Vector2(1155,320), Art.LINE, 1)
	if game.winner < 0:
		Ink.stroke(self,Rect2(400,326,640,144))
		Art.centered(self,heading,Rect2(400,326,640,144),title,50,PAPER)
	else:
		Art.label(self,heading,Vector2(80,120),title,42,PAPER,609)
