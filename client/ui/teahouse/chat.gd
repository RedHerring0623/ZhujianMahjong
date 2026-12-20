extends "res://ui/teahouse/widgets.gd"

const STICKERS := preload("res://assets/teahouse/stickers.webp")
const ACTORS := preload("res://assets/teahouse/actors.webp")
const MOODS := ["你好","鼓掌","好牌","喜欢","笑哭","惊讶","大哭","生气","思考","等等","困了","害羞","喝茶","承让","加油","赢啦",
	"听雨敬茶","让我想想","躲一下","妙啊","小满笑开怀","擂鼓助威","不服气","拿下了",
	"青绫问好","送你一颗心","天哪","打哈欠","砚生偷笑","拜托了","泪如雨下","精彩"]
const SHORTCUTS := ["大家好！","稍等一下","好牌！","承让了","这也能胡？","再来一局","打得漂亮","多谢指教"]
var hub
var wire
var tabs := {}
var rows: VBoxContainer
var latest: Button
var bar: VScrollBar
var updating := false
var local_offset := int(Time.get_time_zone_from_system().bias)*60
var input: LineEdit
var send_button: Button
var wide := false
var timeline := ""
var last_id := 0
var ads := {}
var editing := ""
var full_height := 0.0
var resting_y := 0.0

func setup(host, expanded := false) -> void:
	hub = host
	wire = hub.wire
	wide = size.x>=600
	var room: Dictionary = hub.room
	var w := size.x
	full_height = size.y
	resting_y = position.y
	var panel := box(self,Rect2(Vector2.ZERO,size))
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	bar = rows.get_parent().get_v_scroll_bar()
	bar.value_changed.connect(func(_value): acknowledge())
	var bottom := size.y-hit-15
	var jump_w := 172 if mobile else 119
	latest = btn(self,"新消息 ↓",Rect2(w-jump_w-33,bottom-hit-12,jump_w,hit),_bottom,"selected")
	latest.hide()
	var sw := 116 if mobile else (88 if wide else 62)
	var pad := 8
	var emotes := btn(self,"",Rect2(14,bottom,hit,hit),hub.emotes,"normal","face")
	emotes.tooltip_text = "表情和快捷消息"
	input = field(self,"输入消息",Rect2(14+hit+pad,bottom,w-28-hit-sw-pad*2,hit),160)
	input.text_changed.connect(func(v): wire.drafts[editing] = v)
	input.text_submitted.connect(func(_v): _send())
	send_button = btn(self,"发送",Rect2(w-sw-14,bottom,sw,hit),_send,"gold","",25 if mobile else 18)
	rows.get_parent().set_anchor(SIDE_BOTTOM,1.0)
	for item in [emotes,input,send_button,latest]:
		item.set_anchor(SIDE_BOTTOM,1.0)
		item.set_anchor(SIDE_TOP,1.0)
	wire.inbox_changed.connect(_tabs)
	wire.feed_changed.connect(sync)
	wire.sent.connect(_sent)
	sync()

func fit_keyboard(available: float) -> void:
	# Keep the channel and the composer in view while the message list shrinks.
	# Use the gap beneath the waiting room header before panning the page.
	var minimum := hit*3+46
	var room := floorf(available+position.y-resting_y)-16
	var lift := clampf(minimum-room,0.0,maxf(0.0,resting_y-117))
	position.y = resting_y-lift
	var height := clampf(room+lift,minimum,full_height)
	if is_equal_approx(height,size.y): return
	var follow := _at_bottom()
	size.y = height
	if wire.messages.is_empty():
		sync()
	elif follow:
		await get_tree().process_frame
		if is_inside_tree() and is_visible_in_tree():
			_bottom()

static func sticker(n: int) -> AtlasTexture:
	var art := AtlasTexture.new()
	if n>=16 and n<MOODS.size():
		art.atlas = ACTORS
		# Cut on the transparent seams, leaving room for ribbons and hairpins.
		var x := [0,305,627,940,1254]
		var y := [0,308,622,934,1254]
		var c := n%4
		var r := floori((n-16)/4.0)
		art.region = Rect2(x[c],y[r],x[c+1]-x[c],y[r+1]-y[r]).grow(-1)
	else:
		art.atlas = STICKERS
		var sz := STICKERS.get_size()/4
		n = clampi(n,0,15)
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
		if key=="private" and wide:
			tabs[key].size.x = size.x-tabs[key].position.x-hit-32 if active else (141 if mobile else 108)
		if active and key=="private":
			title = "私聊 · "+wire.channel.name
			tabs[key].tooltip_text = title
		else:
			tabs[key].tooltip_text = ""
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
	var follow := timeline!=key or _at_bottom()
	var previous := last_id
	var position_before := scroll.scroll_vertical
	updating = true
	var live := {}
	for message in wire.messages:
		if message.get("recruit")!=null: live[message.id] = message.taken
	var changed := live!=ads
	ads = live
	if timeline!=key or wire.messages.is_empty() or last_id==0 or changed:
		wipe(rows)
		timeline = key
		last_id = 0
		follow = follow or previous==0
	if wire.messages.is_empty():
		latest.hide()
		updating = false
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
	# Wait for the container to measure wrapped lines and stickers before scrolling.
	var current := last_id
	await get_tree().process_frame
	if not is_inside_tree() or timeline!=key or last_id!=current: return
	updating = false
	if follow:
		_bottom()
	else:
		if changed or removed>0:
			scroll.scroll_vertical = maxi(position_before-roundi(removed),0)
		if current>previous:
			latest.show()
		acknowledge()

func _at_bottom() -> bool:
	return bar.value+bar.page>=bar.max_value-12

func _bottom() -> void:
	bar.value = bar.max_value
	acknowledge()

func acknowledge() -> void:
	if updating or not is_inside_tree() or not is_visible_in_tree() or not _at_bottom(): return
	if hub.dialog!="" and hub.expanded!=self: return
	if editing!=wire.conversation(wire.channel): return
	latest.hide()
	wire.seen_upto = maxi(wire.seen_upto,last_id)

func _message(m: Dictionary, w: float) -> void:
	var pt := 25 if mobile else 18
	var height := 39 if mobile else 31
	var self_message: bool = m.name==hub.session.data.user.name
	var system: bool = m.kind=="system"
	var inline_name := wide and not system
	var name_w := (214 if mobile else 166) if inline_name else 0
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
	var stamp_w := (83 if mobile else 62) if m.has("created") and not system else 0
	var text_w := w-name_w-18-(126 if can_join else 0)-(stamp_w if wide else 0)
	var lines := font.get_multiline_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,text_w,pt,Art.WRAP)
	var content_h := 102 if stamp else maxi(height,ceili(lines.y)+8)
	var total := maxi(top+content_h,hit if not system else 0)
	var line := row(rows,total,Color.TRANSPARENT if wide or system else Color("#0c3034"))
	if not system:
		var width: float = name_w-5 if inline_name else w-21-stamp_w-(123 if can_join else 0)
		var title_h := hit if wide else top
		var who := btn(line,"",Rect2(0,0,w-(123 if can_join else 0),total),hub.message_actions.bind(m),"flat")
		who.accessibility_name = m.name+" 的消息"
		who.tooltip_text = m.name+"　·　查看资料与消息操作"
		var size_icon := mini(title_h-4,50 if mobile else 36)
		picture(line,Scenery.portrait(int(m.get("avatar",0))),Rect2(5,(title_h-size_icon)*0.5,size_icon,size_icon))
		txt(line,m.name,Rect2(12+size_icon,0,width-size_icon-12,title_h),pt,JADE if self_message else GOLD)
		if stamp_w:
			var local := Time.get_datetime_dict_from_unix_time(int(m.created)+local_offset)
			var clock := "%02d:%02d" % [local.hour,local.minute]
			who.tooltip_text = "%s　%d/%d　%s　·　查看消息操作" % [m.name,local.month,local.day,clock]
			txt(line,clock,Rect2(w-stamp_w-7-(123 if can_join else 0),0,stamp_w,title_h),pt-3,FAINT,RIGHT)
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
