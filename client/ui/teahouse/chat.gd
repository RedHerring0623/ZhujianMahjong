extends "res://ui/teahouse/widgets.gd"

const STICKERS := preload("res://assets/teahouse/stickers.webp")
const MOODS := ["你好","鼓掌","好牌","喜欢","笑哭","惊讶","大哭","生气","思考","等等","困了","害羞","喝茶","承让","加油","赢啦"]
const SHORTCUTS := ["大家好！","稍等一下","好牌！","承让了","这也能胡？","再来一局","打得漂亮","多谢指教"]
var hub
var wire
var tabs := {}
var rows: VBoxContainer
var input: LineEdit
var send_button: Button
var wide := false
var timeline := ""
var last_id := 0
var ads := {}
var editing := ""

func setup(host, expanded := false) -> void:
	hub = host
	wire = hub.wire
	wide = size.x>=600
	var room: Dictionary = hub.room
	var w := size.x
	box(self,Rect2(Vector2.ZERO,size))
	var x := 15
	for key in ["world","room","private"]:
		if key=="room" and room.is_empty(): continue
		var tw := (141 if mobile else 108) if wide else (94 if mobile else 93)
		tabs[key] = btn(self,"",Rect2(x,15,tw,hit),_switch.bind(key),"flat","",24 if mobile else 18)
		x += tw+2
	if not expanded:
		btn(self,"",Rect2(w-hit-16,15,hit,hit),hub.open_chat.bind({}),"flat","expand").tooltip_text = "展开聊天"
	else:
		btn(self,"",Rect2(w-hit-16,15,hit,hit),hub.close,"normal","close").accessibility_name = "关闭聊天"
	rows = column(self,Rect2(16,hit+22,w-32,size.y-hit*2-46),3)
	var bottom := size.y-hit-15
	var sw := 116 if mobile else (88 if wide else 62)
	var pad := 8
	btn(self,"",Rect2(14,bottom,hit,hit),hub.emotes,"normal","face").tooltip_text = "表情和快捷消息"
	input = field(self,"输入消息",Rect2(14+hit+pad,bottom,w-28-hit-sw-pad*2,hit),160)
	input.text_changed.connect(func(v): wire.drafts[editing] = v)
	input.text_submitted.connect(func(_v): _send())
	send_button = btn(self,"发送",Rect2(w-sw-14,bottom,sw,hit),_send,"gold","",25 if mobile else 18)
	wire.inbox_changed.connect(_tabs)
	wire.feed_changed.connect(sync)
	wire.sent.connect(_sent)
	sync()

static func sticker(n: int) -> AtlasTexture:
	var art := AtlasTexture.new()
	art.atlas = STICKERS
	var sz := STICKERS.get_size()/4
	art.region = Rect2(Vector2(n%4,floori(n/4.0))*sz,sz).grow(-2)
	art.filter_clip = true
	return art

func _tabs() -> void:
	if not is_inside_tree(): return
	for key in tabs:
		var active: bool = wire.channel.get("channel","")==key
		var count := int(wire.inbox.get(key,0))
		if key=="world" and not wire.world_alerts: count = 0
		var title: String = {"world":"全服","room":"房间","private":"私聊"}[key]
		tabs[key].text = title+(" "+str(mini(count,99)) if not active and count>0 else "")
		button_style(tabs[key],"selected" if active else "flat")

func _switch(key: String) -> void:
	match key:
		"private": hub.choose_private()
		"world": wire.listen({"channel":"world"})
		"room": wire.listen({"channel":"room","code":hub.room.code})

func sync() -> void:
	if not is_inside_tree() or not is_visible_in_tree(): return
	_tabs()
	var key: String = wire.conversation(wire.channel)
	if editing!=key:
		editing = key
		input.text = wire.drafts.get(key,"")
		input.placeholder_text = "私聊 "+wire.channel.name if key.begins_with("private/") else ("发到房间" if key.begins_with("room/") else "发到全服")
	input.editable = not key.is_empty()
	send_button.disabled = key.is_empty()
	var scroll: ScrollContainer = rows.get_parent()
	var bar := scroll.get_v_scroll_bar()
	var follow := bar.value+bar.page>=bar.max_value-12
	var live := {}
	for message in wire.messages:
		if message.get("recruit")!=null: live[message.id] = message.taken
	var changed := live!=ads
	ads = live
	if timeline!=key or wire.messages.is_empty() or last_id==0 or changed:
		wipe(rows)
		timeline = key
		last_id = 0
		follow = follow or not changed
	if wire.messages.is_empty():
		var prompt := "还没有消息，和牌友打个招呼吧" if key else "请先选择聊天频道"
		var h := scroll.size.y-5
		var empty := row(rows,h,Color.TRANSPARENT)
		txt(empty,prompt,Rect2(0,0,scroll.size.x,h),25 if mobile else 18,FAINT,MIDDLE)
		return
	var removed := 0.0
	for m in wire.messages:
		if int(m.id)<=last_id: continue
		last_id = int(m.id)
		_message(m,scroll.size.x-16)
		if rows.get_child_count()>100:
			var first: Control = rows.get_child(0)
			removed += first.size.y+3
			rows.remove_child(first)
			first.queue_free()
	if follow:
		scroll.set_deferred("scroll_vertical",214748364)
	elif removed>0:
		scroll.set_deferred("scroll_vertical",maxf(scroll.scroll_vertical-removed,0.0))

func _message(m: Dictionary, w: float) -> void:
	var pt := 25 if mobile else 18
	var height := 39 if mobile else 31
	var self_message: bool = m.name==hub.session.data.user.name
	var system: bool = m.kind=="system"
	var inline_name := wide and not system
	var name_w := (188 if mobile else 142) if inline_name else 0
	var top := (hit-28 if mobile else 33) if not inline_name and not system else 0
	var text: String = m.text
	var recruit: bool = m.kind=="recruit"
	var stamp: bool = m.kind=="sticker"
	if recruit:
		text = "招募已结束"
		if m.recruit:
			var mode := "扩展" if m.modded else "普通"
			text = "招募 · %s　%d / 4　%s房" % [m.title,int(m.taken),mode]
	var can_join: bool = recruit and m.recruit!=null and hub.room.is_empty()
	var text_w := w-name_w-18-(126 if can_join else 0)
	var lines := font.get_multiline_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,text_w,pt,Art.WRAP)
	var content_h := 102 if stamp else maxi(height,ceili(lines.y)+8)
	var total := maxi(top+content_h,hit if not system else 0)
	var line := row(rows,total,Color.TRANSPARENT if wide or system else Color("#0c3034"))
	if not system:
		var width: float = name_w-5 if inline_name else w-21
		var who := btn(line,"",Rect2(0,0,w-(123 if can_join else 0),total),hub.message_actions.bind(m),"flat")
		who.accessibility_name = m.name+" 的消息"
		who.tooltip_text = m.name+"　·　查看资料与消息操作"
		txt(line,m.name,Rect2(7,0,width-9,hit if wide else top),pt,JADE if self_message else GOLD)
	if stamp:
		picture(line,sticker(int(m.text)),Rect2(name_w+6,top,99,99))
	else:
		var msg := txt(line,text,Rect2(name_w+8,top,text_w,content_h if top else total),pt,FAINT if system else PAPER)
		msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		msg.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		if can_join:
			btn(line,"入座",Rect2(w-119,(total-hit)*0.5,116,hit),hub.join.bind(m.recruit,bool(m.locked)),"selected","lock" if m.locked else "quick")

func _send() -> void:
	if not input.editable or input.text.strip_edges().is_empty(): return
	wire.send({"text":input.text})
	if mobile:
		input.release_focus()

func _sent(payload: Dictionary, ok: bool) -> void:
	if ok and editing==wire.conversation(payload) and input.text==payload.get("text",""):
		input.clear()
