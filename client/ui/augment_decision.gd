extends "res://ui/menu_style.gd"

# One input surface for the practice table, local room and online JSON views.
# Selection stays client-side until a complete operation is confirmed.
const Cards = preload("res://game/augments.gd")
const Edits = preload("res://game/augments/edits.gd")
const Item = preload("res://game/augments/item.gd")
const Tiles = preload("res://game/tiles.gd")
const HandTile = preload("res://ui/hand_tile.gd")
const Illustrations = preload("res://ui/augment_art.gd")
var operation := ""
var payload := {}
var submit: Callable
var chosen := []
var mode := 0
var options := []
var selectable := []
var target := -1
var page := 0
var panel := Rect2(64,78,1312,744)

static func risk_mark(risk: Dictionary, face: int) -> String:
	if PackedInt32Array(risk.get("danger",[])).has(face):
		return "险"
	return "安" if PackedInt32Array(risk.get("checked",[])).has(face) else ""

static func discard_hint(board: Dictionary) -> String:
	var risk: Dictionary = board.get("risk",{})
	if board.has("claim_notice"):
		return ("有险 · " if risk.get("warning",false) else "")+board.claim_notice
	return risk_hint(risk)

static func risk_hint(risk: Dictionary) -> String:
	if risk.is_empty():
		return ""
	if not risk.get("card",0):
		if not risk.danger.is_empty(): return "查到险牌 · 红标牌可被点胡"
		return "已查牌面暂时安全" if not risk.checked.is_empty() else ("可查验 %d 种牌面"%risk.charges if risk.charges>0 else "等待对手报听")
	if not risk.warning:
		return "当前可打牌均无点胡风险"
	if not risk.danger.is_empty():
		return "有险 · 红标牌可被点胡"
	return "有险 · 可打牌中有人能胡"

static func open(parent: Control, kind: String, data: Dictionary, callback: Callable) -> void:
	if parent.has_node("AugmentDecision"):
		return
	var picker = new()
	picker.name = "AugmentDecision"
	picker.operation = kind
	picker.submit = callback
	picker.payload = Edits.normalize(data) if kind in ["item","prepare"] else data
	if kind in ["item","prepare"]:
		for i in picker.payload.modes.size():
			picker.selectable.append(Edits.eligible(picker.payload,i))
		picker.mode = maxi(0,picker.selectable.find_custom(func(indices): return not indices.is_empty()))
	parent.add_child(picker)

static func connect_item(bar, parent: Control, board: Dictionary, callback: Callable) -> void:
	if bar.toggle.disabled or Cards.item_kind(bar.card)!="choice":
		return
	var raw: Dictionary = board.get("edits",{}).get(str(bar.card),{})
	if not raw.is_empty():
		var data := Edits.normalize(raw)
		for i in data.modes.size():
			if not Edits.eligible(data,i).is_empty():
				bar.choose.connect(open.bind(parent,"item",raw,callback))
				return
	bar.toggle.disabled = true
	bar.toggle.text += " · 暂无目标"

static func pending(parent: Control, data: Dictionary, callback: Callable) -> bool:
	for kind in ["suits","tail","prepare","pledge"]:
		if data.has(kind):
			open(parent,kind,data.prepare if kind=="prepare" else data,callback)
			return true
	return false

# Each entry is [button label, callback]. Existing board layouts decide where
# to put the actions, including the phone flow container.
static func actions(parent: Control, board: Dictionary, callback: Callable) -> Array:
	var entries := []
	if board.get("withdraw",false):
		entries.append(["撤听",callback.bind({"op":"withdraw"})])
		if not board.get("win",false):
			entries.append(["继续摸切",callback.bind({"op":"continue_listen"})])
	var risk: Dictionary = board.get("risk",{})
	if risk.get("remaining",0)>0:
		entries.append(["查牌 · %d"%risk.remaining,open.bind(parent,"probe",board,callback)])
	if risk.get("charges",0)>0:
		var paid := board.duplicate()
		paid.risk = risk.duplicate()
		paid.risk.card = risk.inspect
		paid.risk.remaining = risk.charges
		paid.risk.checked = risk.inspected
		entries.append(["查险 · %d"%risk.charges,open.bind(parent,"probe",paid,callback)])
	if risk.get("guard",0)>0 and risk.danger.any(func(face):return int(face)!=int(risk.get("protected_face",-1))):
		entries.append(["横放",open.bind(parent,"guard",board,callback)])
	for grid in board.get("collections",[]):
		entries.append(["%s +%d"%[Cards.CARDS[int(grid.card)].title,grid.bonus],open.bind(parent,"grid",grid,callback)])
	return entries

func _ready() -> void:
	super()
	size = Vector2(1440,900)
	z_index = 12
	mouse_filter = MOUSE_FILTER_STOP
	_rebuild()

func cancel() -> bool:
	if operation in ["suits","tail","prepare","pledge"]:
		if not chosen.is_empty() or target>=0:
			_select_mode(mode)
			return true
		return false
	get_parent().remove_child(self)
	queue_free()
	return true

func _button(caption: String, box: Rect2, action: Callable, primary := false) -> Button:
	var b := button(self,caption,action)
	b.add_theme_font_size_override("font_size",26 if Phone.active else 22)
	if primary:
		Ink.primary_button(b)
	if Phone.active:
		box.size.y = maxf(box.size.y,72)
	b.position = box.position
	b.size = box.size
	return b

func _label(caption: String, rect: Rect2, pt := 23, ink := Art.DIM) -> Label:
	var l := label(self,"",pt,ink)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = rect.position
	l.size = rect.size
	l.text = caption
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _draw() -> void:
	draw_rect(Phone.screen if Phone.active else Rect2(0,0,1440,900),Color("#021115b9"))
	Ink.panel(self,panel,Ink.INK,Ink.GOLD)
	Ink.rule(self,Vector2(720,panel.position.y+110),panel.size.x/2-40,Ink.LINE)
	var card := int(payload.get("effect_card",payload.get("card",0)))
	if operation in ["probe","guard"]:
		card = int(payload.risk.get("card",0))
	if card>0:
		var texture := Illustrations.icon(card)
		if texture:
			draw_texture_rect(texture,Rect2(panel.position+Vector2(39,23),Vector2(94,64)),false)
	if operation=="grid":
		_draw_grid()

func _rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	match operation:
		"pledge":
			panel = Rect2(64,127,1312,630)
			_pledge()
		"suits","tail":
			panel = Rect2(302,240,836,366)
			_selection()
		"probe","guard":
			panel = Rect2(64,187,1312,485)
			_risk()
		"item","prepare":
			_edit()
		"grid":
			panel = Rect2(199,142,1042,603)
			var card := int(payload.card)
			_label(Cards.CARDS[card].title+"  ·  已得 %d 番"%payload.bonus,Rect2(395,165,650,65),36,Ink.GOLD)
			_button("返回",Rect2(1065,166,138,64),cancel)
			_label(Art.keep_units(Cards.rule(card)),Rect2(245,258,950,92),23 if Phone.active else 21,Art.IVORY)
	queue_redraw()

func _pledge() -> void:
	var id := int(payload.effect_card)
	var title: String = Cards.CARDS[id].title
	_label(title+"  ·  本局选择",Rect2(258,146,924,70),36,Ink.GOLD)
	_label(Art.keep_units(Cards.rule(id)),Rect2(150,253,1140,120),26,Art.IVORY)
	_hand(Array(PackedInt32Array(payload.hand)),[],404,int(payload.wildcard))
	for btn in get_children():
		if btn is HandTile: btn.modulate = Color.WHITE
	_label("确认后本局不能反悔",Rect2(250,545,940,46),22)
	_button("本局放弃",Rect2(386,619,292,84),submit.bind({"op":"pledge","value":0,"card":id}))
	_button(Cards.trait_for(id,"pledge").name,Rect2(759,619,292,84),submit.bind({"op":"pledge","value":1,"card":id}),true)

func _selection() -> void:
	var suit := operation=="suits"
	var season: bool = suit and payload.suits[0]>=34
	var message := ("选择季节" if season else "选择起手花色") if suit else "选择杠后补牌"
	_label(Cards.CARDS[int(payload.effect_card)].title+"  ·  "+message,Rect2(452,259,652,70),32,Ink.GOLD)
	var values: Array = payload.suits if suit else payload.tail
	var step := 191 if suit else 119
	for i in values.size():
		var face := int(values[i])
		var x := 720+(i-values.size()*0.5)*step
		var cmd := {"op":"choose_suit" if suit else "supplement","value":face if suit else i}
		var b := _button(Tiles.SUITS[face] if suit and not season else "",Rect2(x+8,406,step-16,104),submit.bind(cmd))
		b.accessibility_name = Tiles.SUITS[face] if suit and not season else Tiles.title(face)
		if not suit or season:
			b.draw.connect(_faces.bind(b,[face],62,int(payload.get("wildcard",-1))))
	var hint := "左起为牌尾，未选的牌保持原顺序"
	if suit:
		var pick := Cards.trait_for(int(payload.effect_card),"pick")
		hint = "已选花色用于本局改牌" if not pick.is_empty() else "选定后开始发牌，点数随机"
		if season:
			hint = "全桌收花均计入，含起手补花"
		elif pick.has("ranks"):
			hint = "起手获得所选花色的 "+"、".join(pick.ranks.map(func(n): return str(int(n))))+" 点"
	_label(hint,Rect2(334,525,772,51),25)

func _faces(b: Button, faces: Array, width: int, wild := -1) -> void:
	var step := width+3
	var center := b.size/2-Vector2(0,2)
	if operation=="suits" and faces.size()==1 and faces[0]>=34:
		center.x -= 27
		Art.centered(b,heading,Rect2(b.size.x-77,0,60,b.size.y),Tiles.title(faces[0]),35,Ink.GOLD)
	var extent := Vector2(width,width*1.35)
	for i in faces.size():
		var area := Rect2(center+Vector2((i-(faces.size()-1)*0.5)*step,0)-extent/2,extent)
		Art.face(b,area,faces[i])
		if faces[i]==wild:
			Art.wildcard_corner(b,font,area)

func _hand(hand: Array, enabled: Array, y: int, wild: int, risk := {}) -> void:
	var dx := mini(86,1230/maxi(1,hand.size()))
	var left := 720.0-dx*hand.size()/2.0
	for i in hand.size():
		var b := HandTile.new()
		b.tile = int(hand[i])
		b.is_wildcard = b.tile==wild
		b.risk_mark = risk_mark(risk,b.tile)
		b.playable = i in enabled or i in chosen
		b.disabled = not b.playable
		b.modulate = Color.WHITE if b.playable else Color("#6a827d")
		b.accessibility_name = Tiles.title(b.tile)
		b.set_meta("index",i)
		b.selection_order = chosen.find(i)
		b.position = Vector2(left+i*dx+4,y-10*int(b.selection_order>=0))
		b.size = Vector2(dx-8,119)
		b.pressed.connect(_pick.bind(i))
		add_child(b)

func _pick(i: int) -> void:
	if operation=="probe":
		var cmd := {"op":"probe","value":int(payload.hand[i])}
		if payload.risk.get("inspect",0) and payload.risk.card==payload.risk.inspect:
			cmd.card = int(payload.risk.inspect)
		submit.call(cmd)
		return
	var cap: int = (1 if payload.get("pair",[]).is_empty() else 2) if operation=="guard" else payload.modes[mode].max
	if i in chosen:
		if operation=="guard" and chosen[0]==i:
			chosen.clear()
		else:
			chosen.erase(i)
	else:
		if chosen.size()==cap:
			chosen.pop_back()
		chosen.append(i)
	page = 0
	target = -1
	_rebuild()

func _risk() -> void:
	var protect := operation=="guard"
	var pair: bool = not payload.get("pair",[]).is_empty()
	var risk: Dictionary = payload.risk
	var dangerous := PackedInt32Array(risk.danger)
	var checked := PackedInt32Array(risk.checked)
	var caption := "横放弃牌" if protect else "查验牌面  ·  还可查 %d 种"%risk.remaining
	_label(caption,Rect2(374,203,692,74),36,Ink.GOLD)
	_button("取消",Rect2(1162,206,169,70),cancel)
	var note := "选择一张可打的牌，查验它能否被点胡。仅消耗一次查验机会。"
	if protect:
		note = "先选横放的险牌，再选正常打出的第二张" if pair else "选择一张险牌横放，其他人不能对它应牌"
		if risk.has("protected_face"): note+="。受护的%s不能同时打出"%Tiles.title(int(risk.protected_face))
	_label(note,Rect2(108,308,1224,51),25,Art.IVORY)
	var hand := Array(PackedInt32Array(payload.hand))
	var locks := Array(PackedInt32Array(payload.get("locks",[])))
	var enabled := []
	for i in hand.size():
		var tile: int = hand[i]
		if not payload.get("meld_discard",false) and locks.has(tile):
			locks.erase(tile)
			continue
		if protect and tile!=int(risk.get("protected_face",-1)) and ((pair and not chosen.is_empty()) or dangerous.has(tile)):
			enabled.append(i)
		elif not protect and not checked.has(tile):
			enabled.append(i)
	_hand(hand,enabled,388,int(payload.wildcard),risk)
	if protect:
		var faces := chosen.map(func(i): return hand[i])
		var ready := faces.size()==(2 if pair else 1)
		var normal := _button("确认横放",Rect2(986,556,280,77),submit.bind({"op":"guard","tiles":faces}),true)
		normal.disabled = not ready
		var sorted := faces.duplicate()
		sorted.sort()
		if ready and payload.get("listen_discards",[]).any(func(values): return Array(PackedInt32Array(values))==sorted):
			_button("横放并听牌",Rect2(709,556,252,77),submit.bind({"op":"guard","tiles":faces,"value":1}))
		if not chosen.is_empty():
			_label("横放 "+Tiles.title(faces[0]),Rect2(121,555,372,76),26,Ink.GOLD)
	else:
		_label("查验后，已查的手牌会标记为「安」或「险」。",Rect2(125,547,1190,68),23)

func _select_mode(i: int) -> void:
	mode = i
	page = 0
	target = -1
	chosen.clear()
	_rebuild()

func _page(delta: int) -> void:
	page += delta
	target = -1
	_rebuild()

func _target(i: int) -> void:
	target = i
	_rebuild()

func _edit() -> void:
	var opening := operation=="prepare"
	var action: Dictionary = payload.modes[mode]
	var card: int = payload.card
	_label(Cards.CARDS[card].title,Rect2(270,102,900,62),38,Ink.GOLD)
	if opening:
		_button("此次跳过" if payload.get("pung",false) or payload.get("remaining",0)>0 else "本局跳过",Rect2(1132,102,204,65),submit.bind({"op":"skip_prepare"}))
	else:
		_button("取消",Rect2(1165,102,171,65),cancel)
	var count := str(action.max) if action.min==action.max else "%d 至 %d"%[action.min,action.max]
	var instruction := "选 %s 张手牌，再选目标牌面"%count
	if not opening and Cards.trait_for(card,"item").has("warning"):
		instruction += "  ·  "+Cards.trait_for(card,"item").warning
	elif payload.get("pung",false):
		instruction = "碰牌后调整  ·  "+instruction
	elif opening and payload.get("remaining",0)>0:
		instruction += "，还可调整 %d 张"%payload.remaining
	elif action.kind=="balance":
		instruction += "，花色与总点数不变"
	elif action.kind in ["added","concealed"]:
		instruction += "，确认后立即开杠"
	elif action.kind=="sequence":
		instruction += "，按点选顺序变为顺子"
	_label(instruction,Rect2(100,195,1240,52),25,Art.IVORY)
	var step := mini(274,1248/payload.modes.size())
	for i in payload.modes.size():
		var m: Dictionary = payload.modes[i]
		var name_text: String = m.name
		if opening and name_text!=Item.MODES[m.kind][0]:
			name_text += " · "+Item.MODES[m.kind][0]
		var tab := _button(name_text,Rect2(720+(i-payload.modes.size()*0.5)*step+5,253,step-10,60),_select_mode.bind(i),i==mode)
		if step<210:
			tab.add_theme_font_size_override("font_size",mini(22,(step-36)/maxi(name_text.length(),1)))
		tab.disabled = selectable[i].is_empty()
	var eligible: Array = selectable[mode]
	_hand(payload.hand,eligible,342,payload.wildcard)
	options = Edits.targets(payload,mode,chosen)
	if options.size()==1:
		target = 0
	if options.is_empty():
		var hint := "请点选上方亮起的手牌"
		if eligible.size()<action.min:
			hint = "当前没有足够的可选手牌"
		elif chosen.size()>=action.min:
			hint = "没有符合条件的目标，请更换手牌"
		_label(hint,Rect2(112,521,1216,80),26)
	else:
		_target_buttons()
	var cmd := {"op":operation,"tiles":chosen.duplicate(),"value":mode,"extra":target}
	if not opening:
		cmd.card = card
	var confirm := _button("确认使用",Rect2(1099,710,226,76),submit.bind(cmd),true)
	confirm.disabled = target<0
	if target>=0:
		var names := PackedStringArray()
		for face in options[target]:
			names.append(Tiles.title(face))
		var summary := "变为  "+"、".join(names)
		if action.kind=="roll_suit":
			summary = "随机换成一张"+["万","筒","条","字"][int(options[target][0])/9]+"牌"
		_label(summary,Rect2(443,712,632,72),26,Ink.GOLD)

func _target_buttons() -> void:
	var cols: int = [0,10,7,5,5][chosen.size()]
	var pages := ceili(float(options.size())/(2*cols))
	var start := page*cols*2
	var total := mini(options.size()-start,cols*2)
	var pitch := 1200/cols
	for i in total:
		var idx := start+i
		var faces: Array = options[idx]
		var n := mini(cols,total-i/cols*cols)
		var rect := Rect2(720+(i%cols-n*0.5)*pitch+4,481+i/cols*104, pitch-8,96)
		var b := _button("",rect,_target.bind(idx),idx==target)
		b.accessibility_name = "、".join(faces.map(Tiles.title))
		b.set_meta("option",idx)
		if payload.modes[mode].kind=="roll_suit":
			b.text = ["万","筒","条","字"][int(faces[0])/9]
			b.accessibility_name = "随机"+b.text+"牌"
		else:
			b.draw.connect(_faces.bind(b,faces,mini(53,(pitch-28)/faces.size()),int(payload.wildcard)))
	if pages>1:
		_button("上一页",Rect2(109,710,125,76),_page.bind(-1)).disabled = page==0
		_label("%d / %d"%[page+1,pages],Rect2(235,710,73,76),22)
		_button("下一页",Rect2(311,710,125,76),_page.bind(1)).disabled = page+1==pages

func _draw_grid() -> void:
	var e := Cards.trait_for(int(payload.card),"collect_lines")
	var same: bool = e.get("same_suit",false)
	var marks := PackedInt32Array(payload.marks)
	var cols := 9 if same else 3
	var step := Vector2(94,100) if same else Vector2(180,104)
	var start := Vector2(720,506)-step*Vector2((cols-1)*0.5,1)
	for family in (3 if same else 1):
		for line in e.lines:
			var points := PackedVector2Array()
			for rank in line:
				var idx: int = family*9+rank-1
				if not marks.has(idx):
					break
				points.append(start+Vector2(idx%cols,idx/cols)*step)
			if points.size()==line.size():
				draw_polyline(points,Ink.GOLD,5,true)
	for i in 3*cols:
		var center := start+Vector2(i%cols,i/cols)*step
		var rect := Rect2(center-Vector2(37,36),Vector2(74,72))
		var text: String = str(i%9+1)+(Tiles.SUITS[i/9] if same else "")
		Art.box(self,rect,Ink.GOLD if marks.has(i) else Ink.SHADE,6,Ink.LINE)
		Art.centered(self,font,rect,text,27,Ink.INK if marks.has(i) else Art.DIM)
	Art.centered(self,font,Rect2(240,660,960,48),"每条线 +%d 番  ·  上限 %d 番"%[e.value,e.max],25,Ink.GOLD)
