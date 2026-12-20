extends "res://ui/menu_style.gd"

# The referee supplies only the viewer's legal groups. All intermediate
# selections, including the order of a prediction, stay inside this control.
signal submitted(cmd: Dictionary)
const Tiles = preload("res://game/tiles.gd")
const Portrait = preload("res://ui/character_art.gd")
var data := {}
var status := {}
var hero := 0
var viewer := 0
var nicknames := []
var own := false
var reason := ""
var hand := []
var groups := []
var selected := []
var first := -1
var pair := []
var drop_count := 0
var choices: Control
var confirm: Button
var start_over: Button

static func open(parent: Control, state: Dictionary, view: Dictionary, id: int, mine: bool, send: Callable, why := "", me := 0, players := []) -> Control:
	var picker = new()
	picker.name = "TechniquePicker"
	picker.status = state
	picker.data = view if mine else {}
	picker.hero = id
	picker.own = mine
	picker.reason = why
	picker.viewer = me
	picker.nicknames = players
	picker.submitted.connect(send)
	parent.add_child(picker)
	return picker

static func names(tiles: Array) -> String:
	return "、".join(tiles.map(func(t): return Tiles.title(int(t))))

static func direction(target: int, me: int) -> String:
	return ["自己","下家","对家","上家"][posmod(target-me,4)]

static func remaining(state: Dictionary, me := 0) -> String:
	if state.has("target"):
		return "等%s出%s"%[direction(int(state.target),me),Tiles.SUITS[int(state.suit)]]
	if state.kind=="predict_suit" and state.used and not state.has("earned"): return "未命中"
	if state.has("earned"): return "胡牌 +%d 番"%state.earned
	if state.faces.is_empty(): return "已用" if state.used else "未用"
	match state.kind:
		"show_chow": return "下摸前" if int(state.draws)==1 else "第%d摸前"%state.draws
		"guard_face": return "已生效" if not state.draws else "%d 摸后"%state.draws
		"predict_wait": return "真 · "+Tiles.title(int(state.truth)) if state.has("truth") else "已报听"
	return ""

func _ready() -> void:
	super()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	hand = Array(PackedInt32Array(data.get("hand",[])))
	for row in data.get("groups",[]):
		groups.append({"tiles":Array(PackedInt32Array(row.tiles)),
			"choices":row.choices.map(func(c):return Array(PackedInt32Array(c)))})
	if groups.is_empty():
		place(button(self,"知道了",close),589,655,262,78)
		return
	drop_count = groups[0].tiles.size()
	choices = Control.new()
	add_child(choices)
	choices.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	choices.mouse_filter = MOUSE_FILTER_IGNORE
	place(button(self,"取消",close),169,711,188,78)
	start_over = button(self,"重选",_reset)
	place(start_over,373,711,188,78)
	confirm = button(self,"确认"+status.name,_submit)
	confirm.name = "ConfirmTechnique"
	Ink.primary_button(confirm)
	place(confirm,971,711,300,78)
	_render()

func close() -> void:
	get_parent().remove_child(self)
	queue_free()

func _reset() -> void:
	selected.clear()
	first = -1
	pair.clear()
	_render()

func _discards() -> Array:
	var tiles := selected.map(func(i):return hand[i])
	if status.kind!="predict_suit": tiles.sort()
	return tiles

func _row() -> Dictionary:
	var tiles := _discards()
	for row in groups:
		if row.tiles==tiles: return row
	return {}

func _source_ok(i: int) -> bool:
	if not drop_count:
		return groups[0].choices.any(func(c):return c[0]==i)
	if selected.size()==drop_count or selected.has(i): return false
	var drops := _discards()
	drops.append(hand[i])
	if status.kind=="predict_suit":
		return groups.any(func(row):return row.tiles.slice(0,drops.size())==drops)
	drops.sort()
	return groups.any(func(row):return row.tiles==drops if drops.size()==drop_count else row.tiles.has(hand[i]))

func _pick_hand(i: int) -> void:
	if selected.has(i):
		if status.kind=="predict_suit": selected.clear()
		else: selected.erase(i)
		first = -1
		pair.clear()
	elif not drop_count:
		first = i
		pair.clear()
	else:
		if selected.size()==drop_count: _reset()
		if _source_ok(i): selected.append(i)
	_render()

func _options() -> Array:
	var row := _row()
	var result := []
	if row.is_empty() or (not drop_count and first<0): return result
	for choice in row.choices:
		var next := -1
		if first<0:
			next = choice[0]
			if status.kind=="show_chow" and choice[1] not in result:
				result.append(choice[1])
		elif first==choice[0]:
			next = choice[1]
		elif status.kind=="show_chow" and first==choice[1]:
			next = choice[0]
		if next>=0 and next not in result: result.append(next)
	result.sort()
	return result

func _pick_face(face: int) -> void:
	if face not in _options(): return
	if status.kind in ["guard_face","predict_suit"]:
		pair = [face,-1]
	elif first<0:
		first = face
	else:
		pair = [first,face]
		if status.kind=="show_chow": pair.sort()
	_render()

func _submit() -> void:
	if pair.size()!=2 or not _row().get("choices",[]).has(pair): return
	var cmd := {"op":"technique","tiles":_discards(),"value":pair[0],"extra":pair[1]}
	confirm.disabled = true
	# The receiver may synchronously rebuild the table.
	get_parent().remove_child(self)
	submitted.emit(cmd)
	queue_free()

func _tile(name_tag: String, face: int, box: Rect2, action: Callable, enabled: bool, picked: bool, tag := "") -> void:
	var b := BaseButton.new()
	b.name = name_tag
	b.position = box.position-Vector2(0,8 if picked else 0)
	b.size = box.size
	b.accessibility_name = Tiles.title(face)+tag
	b.disabled = not enabled
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND if enabled else CURSOR_ARROW
	b.pressed.connect(action)
	b.draw.connect(func():
		var rect := Rect2(Vector2.ZERO,b.size)
		if picked or (enabled and (b.is_hovered() or b.has_focus())):
			Art.box(b,rect.grow(4),Ink.GOLD if picked else Ink.JADE,8)
		Art.face(b,rect,face)
		if not enabled and not picked: Art.box(b,rect,Color("#07191d96"),6)
		if not tag.is_empty():
			Art.centered(b,font,Rect2(0,b.size.y+4,b.size.x,27),tag,18,Ink.GOLD))
	b.mouse_entered.connect(b.queue_redraw)
	b.mouse_exited.connect(b.queue_redraw)
	choices.add_child(b)

func _render() -> void:
	for b in choices.get_children():
		choices.remove_child(b)
		b.queue_free()
	confirm.disabled = pair.is_empty()
	start_over.disabled = selected.is_empty() and first<0
	var locks := Array(PackedInt32Array(data.locks))
	var bench := Array(PackedInt32Array(data.bench))
	var pickups := Array(PackedInt32Array(data.pickups))
	for i in hand.size():
		var face: int = hand[i]
		var locked := locks.has(face)
		var stored := bench.has(face)
		if locked: locks.erase(face)
		if stored: bench.erase(face)
		var tag := "锁" if locked else ("癞" if face==int(data.wildcard) else ("备" if stored else ("摸" if i in pickups else "")))
		var enabled: bool = _source_ok(i) and (not locked or (drop_count>0 and data.meld_discard))
		var picked: bool = selected.has(i) or (not drop_count and first==i)
		var rect := Rect2(686+(i-(hand.size()-1)*0.5)*78,318,68,93)
		_tile("Hand%d"%i,face,rect,_pick_hand.bind(i),enabled or picked,picked,tag)
	var values := _options()
	if status.kind=="predict_suit":
		for offset in range(1,4):
			var seat := (viewer+offset)%4
			var caption := direction(seat,viewer)
			if nicknames.size()==4:
				caption += "  ·  "+str(nicknames[seat]).left(7)
			var b := button(choices,caption,_pick_face.bind(seat))
			b.name = "Seat%d"%seat
			b.disabled = seat not in values
			b.clip_text = true
			b.add_theme_font_size_override("font_size",25)
			place(b,174+(offset-1)*370,511,352,86)
			if pair==[seat,-1]: Ink.primary_button(b)
		queue_redraw()
		return
	var review: bool = not pair.is_empty() and status.kind in ["show_chow","predict_wait"]
	if review: values = pair.duplicate()
	var stride := minf(78,1152.0/maxi(1,values.size()))
	for i in values.size():
		var face: int = values[i]
		var extent := Vector2(stride-10,(stride-10)*1.36)
		var rect := Rect2(Vector2(720+(i-(values.size()-1)*0.5)*stride,554)-extent/2,extent)
		var chosen: bool = not pair.is_empty() and (pair[0]==face if status.kind=="guard_face" else face in pair)
		var tag := ""
		if review and status.kind=="predict_wait":
			tag = "真" if i==0 else "假"
		_tile("Face%d"%face,face,rect,_pick_face.bind(face),not review,chosen,tag)
	queue_redraw()

func _step_text() -> String:
	if status.kind=="predict_suit":
		if selected.is_empty(): return "先选一张非癞子数牌，再指定对手"
		var suit: String = Tiles.SUITS[int(hand[selected[0]])/9]
		if selected.size()<drop_count: return "首张为%s　·　再选一张一起打出"%suit
		return "选一位对手　·　猜对方下次先出%s"%suit
	if not pair.is_empty():
		match status.kind:
			"show_chow": return "亮搭已选好　·　两张牌仍留在手中"
			"predict_wait": return "两张牌将按牌面排序公开　·　只有你知道真假"
			"guard_face": return "已选好保护牌面　·　最后一张离手时失效"
			"river_complement": return "只改变这张手牌　·　两家弃牌留在原处"
	if not drop_count:
		return "选择点亮的目标牌" if first>=0 else "先选要改的手牌，再选同门目标"
	if selected.size()!=drop_count:
		return "先选报听要打出的牌" if status.kind=="predict_wait" else "先选出要打出的牌，亮出的牌仍留在手里"
	match status.kind:
		"show_chow": return "选出要亮的搭子" if first<0 else "已选%s　·　再选一张组成搭子"%Tiles.title(first)
		"guard_face": return "选择要保护的牌面"
		"predict_wait": return "先选实际能胡的真牌" if first<0 else "真牌为%s　·　再配一张同类假牌"%Tiles.title(first)
	return ""

func _summary() -> String:
	if pair.is_empty(): return "确认后才会使用本局机会"
	var prefix := "打出"+names(_discards())+"　·　"
	match status.kind:
		"river_complement":
			var next := "吃碰后改牌，仍须出牌" if data.pickups.is_empty() else "改牌后可出牌，成和可自摸"
			return Tiles.title(hand[first])+"　→　"+Tiles.title(pair[1])+"　·　"+next
		"show_chow":
			var outs := []
			var a: int = pair[0]
			for n in range(maxi(a/9*9,pair[1]-2),mini(a/9*9+6,a)+1):
				outs.append(n*3+3-a-pair[1])
			return prefix+"亮"+names(pair)+"　·　可吃"+names(outs)
		"predict_suit": return prefix+"指定"+direction(pair[0],viewer)+"　·　猜中后胡牌加 %d 番"%status.reward
		"guard_face": return prefix+"保护"+Tiles.title(pair[0])+"　·　本次弃牌仍可被胡"
		"predict_wait": return prefix+"报听　·　真牌 "+Tiles.title(pair[0])+"　·　假牌 "+Tiles.title(pair[1])
	return ""

func _rule_text() -> String:
	if hero:
		var info: Dictionary = Portrait.Characters.ROSTER[hero]
		return info.active+"  "+info.passive+" · "+info.effect
	match status.kind:
		"river_complement": return "用己方河尾和对手河中同点异门的牌，改出第三门同点数牌。"
		"show_chow": return "亮一搭，第 %d 次主动摸牌前可用它吃任意一家。吃成后胡牌加 %d 番。"%[status.interval,status.reward]
		"predict_suit": return "打非癞子数牌并选对手，若对方下次打出同门牌，本局胡牌加 %d 番。双出看首张。"%status.reward
		"guard_face": return "标记一张余牌。第 %d 次主动摸牌起，首次打出同面牌不能被点胡。"%status.interval
		"predict_wait": return "报听亮出一真一假两种同类牌，胡到真牌加 %d 番。"%status.reward
	return ""

func _draw() -> void:
	draw_rect(Phone.screen,Color("#031418cf"))
	if groups.is_empty():
		_info()
		return
	Ink.panel(self,Rect2(94,87,1252,739),Color("#082629fc"),Ink.GOLD)
	if hero: Portrait.avatar(self,Rect2(132,110,78,78),hero)
	Ink.rule(self,Vector2(720,139),340,Ink.LINE,121)
	Art.centered(self,heading,Rect2(410,104,620,67),status.name,46,Ink.PAPER)
	Portrait.line(self,font,Rect2(130,185,1180,46),_rule_text(),25 if Phone.active else 22,Art.IVORY,true)
	draw_line(Vector2(140,244),Vector2(1300,244),Art.LINE)
	var prompt := "选择要改的手牌" if not drop_count else ("选择要打出的牌　%d / %d"%[selected.size(),drop_count])
	Art.centered(self,font,Rect2(185,250,1070,45),prompt,26,Ink.GOLD)
	Art.centered(self,font,Rect2(145,446,1150,44),_step_text(),25,Ink.JADE)
	Portrait.line(self,font,Rect2(142,625,1156,60),_summary(),29,Ink.PAPER,true)

func _info() -> void:
	Ink.panel(self,Rect2(183,135,1074,638),Color("#09272afe"),Ink.GOLD)
	var name_text: String = status.name
	if hero:
		var info: Dictionary = Portrait.Characters.ROSTER[hero]
		name_text = info.name+"　·　"+info.trade
		draw_texture_rect(Portrait.portrait(hero),Rect2(216,170,306,408),false)
		draw_rect(Rect2(216,170,306,408),Ink.GOLD,false,2)
		for i in 2:
			var prefix: String = ("被动　"+info.passive) if i else ("主动　"+status.name)
			Art.label(self,heading,Vector2(561,299+i*124),prefix,32,Ink.JADE if i else Ink.GOLD)
			draw_multiline_string(font,Vector2(561,342+i*124),info.effect if i else info.active,HORIZONTAL_ALIGNMENT_LEFT,646,25,-1,Art.IVORY,Art.WRAP)
	else:
		draw_multiline_string(font,Vector2(234,335),_rule_text(),HORIZONTAL_ALIGNMENT_CENTER,972,28,-1,Art.IVORY,Art.WRAP)
	Art.centered(self,heading,Rect2(544 if hero else 183,170,678 if hero else 1074,70),name_text,42,Ink.PAPER)
	var details := remaining(status,viewer)
	if not status.faces.is_empty():
		details = names(status.faces)+"　·　"+details
	elif own and not status.used:
		details = data.get("reason",reason)
	if data.has("targets") and not data.targets.is_empty():
		details += "　·　点亮 "+names(data.targets)
	Portrait.line(self,font,Rect2(228,589,984,50),details,28,Ink.GOLD,true)
