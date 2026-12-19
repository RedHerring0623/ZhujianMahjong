extends "res://ui/teahouse/widgets.gd"

const PRESENCE := {"idle":"空闲","waiting":"房间中","playing":"对局中","finished":"结算中","offline":"离线"}
var hub
var tab := 0
var rows: VBoxContainer
var tabs := []
var action: Button
var recent := []
var cached := []
var inviting := false

func setup(host, initial := 0, invites := false) -> void:
	hub = host
	tab = initial
	inviting = invites
	var w := size.x
	box(self,Rect2(Vector2.ZERO,size))
	var labels := ["好友","消息","最近"]
	var step := (w-36)/3
	for i in labels.size():
		tabs.append(btn(self,labels[i],Rect2(18+i*step,21,step-3,hit),_switch.bind(i),"flat","",25 if mobile else 19))
	rows = column(self,Rect2(17,hit+36,w-34,size.y-2*hit-82),6)
	action = btn(self,"添加好友",Rect2(20,size.y-hit-25,w-40,hit+4),hub.add_friend,"normal","add")
	hub.wire.inbox_changed.connect(sync)
	hub.wire.detail.connect(_detail)
	_switch(initial)

func _detail(route: String, value: Dictionary) -> void:
	if route=="history" and is_inside_tree():
		recent = value.recent
		sync()

func _switch(index: int) -> void:
	tab = index
	if tab==2:
		hub.wire.inspect("history")
	for i in tabs.size():
		button_style(tabs[i],"selected" if i==index else "flat")
	sync()

func sync() -> void:
	if not is_inside_tree(): return
	var data: Dictionary = hub.session.data
	var changes := [tab,data.friends,data.challenges,hub.wire.inbox.threads,recent,hub.room.get("members",[])]
	if changes==cached:
		return
	cached = changes
	var scroll: ScrollContainer = rows.get_parent()
	var old := scroll.scroll_vertical
	wipe(rows)
	var requests := 0
	var online := 0
	for f in data.friends:
		if not f.accepted and not f.outgoing: requests += 1
		if f.accepted and f.presence!="offline": online += 1
	var messages: int = data.challenges.size()+requests+int(hub.wire.inbox.private)
	tabs[0].text = "好友 %d" % online
	tabs[1].text = "消息"+(" %d" % mini(99,messages) if messages else "")
	if tab==1:
		for letter in data.challenges:
			_person(letter,"邀你入座","查看",hub.letter.bind(letter),GOLD)
		for f in data.friends:
			if not f.accepted and not f.outgoing:
				_person(f,"申请加好友","处理",hub.friend_request.bind(f),GOLD)
		for thread in hub.wire.inbox.threads:
			var status := "%d 条未读" % thread.unread if thread.unread else "最近私聊"
			_person(thread,status,"私聊",hub.private_chat.bind(thread.name),JADE)
	elif tab==2:
		for p in recent:
			_person(p,"%d 积分" % p.points,"资料",hub.profile.bind(p.name))
	else:
		for f in data.friends:
			if not f.accepted:
				if f.outgoing:
					_person(f,"已申请","资料",hub.profile.bind(f.name))
				else:
					_person(f,"申请加好友","处理",hub.friend_request.bind(f),GOLD)
				continue
			var status: String = PRESENCE.get(f.presence,"离线")
			var tint := JADE if f.presence=="idle" else (FAINT if f.presence=="offline" else GOLD)
			if inviting:
				var available: bool = f.presence in ["idle","offline"]
				var sent: bool = int(hub.wire.sent_invites.get(f.name,0))>hub.wire.now()
				var label := "已邀请" if sent else ("邀请" if available else "忙碌")
				var b := _person(f,status,label,hub.challenge.bind(f.name),tint)
				b.disabled = not available or sent
			else:
				_person(f,status+" · %d 分"%f.points,"私聊",hub.private_chat.bind(f.name),tint)
	if rows.get_child_count()==0:
		var w := scroll.size.x-8
		var h := scroll.size.y
		var empty := row(rows,h-5,Color.TRANSPARENT)
		picture(empty,Scenery.portrait(0),Rect2(w*0.5-54,h*0.5-118,108,108))
		var title: String = ["相逢即是有缘","暂无新消息","还没遇到牌友"][tab]
		txt(empty,title,Rect2(0,h*0.5+4,w,55),33 if mobile else 27,GOLD,MIDDLE,true)
		var sub: String = ["输入好友用户名，邀请他来一局","好友申请和邀请会出现在这里","结算后可以找回最近的同桌"][tab]
		txt(empty,sub,Rect2(0,h*0.5+66,w,44),24 if mobile else 17,FAINT,MIDDLE)
	scroll.set_deferred("scroll_vertical",old)

func _person(p: Dictionary, status: String, caption: String, action_for: Callable, tint := FAINT) -> Button:
	var h := 101 if mobile else 78
	var width: float = rows.get_parent().size.x-15
	var w := 140 if mobile else 83
	var line := row(rows,h)
	var link := btn(line,"",Rect2(0,0,width-w-12,h),hub.profile.bind(p.name),"flat")
	link.accessibility_name = p.name+"的资料"
	link.tooltip_text = p.name
	picture(line,Scenery.portrait(int(p.avatar)),Rect2(7,9,h-18,h-18))
	txt(line,p.name,Rect2(h,6,width-w-h-10,h*0.45),27 if mobile else 21,PAPER)
	txt(line,status,Rect2(h,h*0.48,width-w-h-7,h*0.46),22 if mobile else 17,tint)
	return btn(line,caption,Rect2(width-w-4,(h-hit)/2.0,w,hit),action_for,"normal","",25 if mobile else 18)
