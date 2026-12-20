extends "res://ui/teahouse/widgets.gd"

var hub

func setup(host, route: String, data: Dictionary) -> void:
	hub = host
	match route:
		"profile": _profile(data)
		"history": _history(data.games)
		"ranking": _ranking(data.ranking)

func _profile(data: Dictionary) -> void:
	picture(self,Scenery.portrait(int(data.avatar)),Rect2(20,21,158,158))
	var me: bool = data.name==hub.session.data.user.name
	txt(self,data.name,Rect2(200,8,566,65),39,GOLD,LEFT,true)
	txt(self,"%+d 积分" % data.points,Rect2(201,79,565,48),32)
	txt(self,"计分对局  %d 场　·　净胜  %d 场" % [data.games,data.positive],Rect2(201,137,560,49),24,FAINT)
	txt(self,"场次从茶楼版本开始统计，扩展房不计入。",Rect2(14,200,755,43),22,FAINT)
	var nickname: String = data.name
	if me:
		var prefs: Dictionary = hub.session.data.user
		btn(self,"更换头像",Rect2(14,281,355,77),_avatars,"normal","person")
		btn(self,"联机战绩",Rect2(389,281,366,77),hub.history,"normal","history")
		btn(self,"邀请免打扰 · "+("开" if prefs.quiet else "关"),Rect2(14,373,355,77),
			hub.request.bind("preferences",{"quiet":not prefs.quiet}),"normal","notice")
		btn(self,"屏蔽名单",Rect2(389,373,366,77),_blocked,"normal","ban")
		var b := btn(self,"",Rect2(14,465,355,77),func(): pass,"normal","friends")
		var c := btn(self,"",Rect2(389,465,366,77),func(): pass,"normal","chat")
		var sync := func():
			b.text = "好友上线提醒 · "+("开" if hub.wire.friend_alerts else "关")
			c.text = "全服未读提醒 · "+("开" if hub.wire.world_alerts else "关")
		sync.call()
		b.pressed.connect(func():
			hub.wire.friend_alerts = not hub.wire.friend_alerts
			sync.call())
		c.pressed.connect(func():
			hub.wire.world_alerts = not hub.wire.world_alerts
			hub.wire.inbox_changed.emit()
			sync.call())
		txt(self,"上线和全服提醒仅对本次登录生效。",Rect2(12,565,745,46),22,FAINT)
		return
	var payload := {"name":nickname}
	if hub.session.data.blocked.has(nickname):
		btn(self,"解除屏蔽",Rect2(12,290,740,80),hub.request.bind("unblock",payload))
		return
	if hub.friend(nickname):
		btn(self,"私聊",Rect2(14,282,356,75),hub.private_chat.bind(nickname),"gold","chat")
		for p in hub.session.data.friends:
			if p.name!=nickname: continue
			if hub.room.is_empty() and p.room_code!=null:
				btn(self,"加入好友房间",Rect2(390,282,365,75),hub.join.bind(p.room_code),"normal","play")
			elif not hub.room.is_empty() and hub.room.status=="waiting":
				btn(self,"邀请入房",Rect2(390,282,365,75),hub.challenge.bind(nickname),"normal","letter")
		btn(self,"删除好友",Rect2(14,386,356,75),
			hub.confirm.bind("删除好友","解除与 "+nickname+" 的好友关系？","确认删除",hub.request.bind("unfriend",payload),true),"danger")
	else:
		btn(self,"添加好友",Rect2(14,282,356,75),hub.request.bind("friend",payload),"gold","add")
	btn(self,"屏蔽玩家",Rect2(390,386,365,75),hub.hide_player.bind(nickname),"danger","ban")

func _avatars() -> void:
	var host = hub
	var p: Control = host.popup("avatars","选择头像",Vector2(777,700))
	for i in 12:
		var rect := Rect2(48+i%4*173,128+floori(i/4.0)*181,158,171)
		var b := btn(p,"",rect,host.request.bind("preferences",{"avatar":i}),
			"selected" if i==host.session.data.user.avatar else "flat")
		b.accessibility_name = Scenery.PORTRAITS[i]
		picture(b,Scenery.portrait(i),Rect2(14,2,130,130))
		txt(b,Scenery.PORTRAITS[i],Rect2(4,130,150,34),21,PAPER,MIDDLE)

func _blocked() -> void:
	var host = hub
	var p: Control = host.popup("blocked","屏蔽名单",Vector2(720,669))
	var rows := column(p,Rect2(36,128,648,501))
	if host.session.data.blocked.is_empty():
		txt(p,"还没有屏蔽任何玩家",Rect2(30,279,660,78),27,FAINT,MIDDLE)
	for nickname in host.session.data.blocked:
		var item := row(rows,92)
		txt(item,nickname,Rect2(24,0,380,92),25)
		btn(item,"解除屏蔽",Rect2(411,10,200,72),host.request.bind("unblock",{"name":nickname}))

func _history(games: Array) -> void:
	var rows := column(self,Rect2(0,0,770,632),11)
	if games.is_empty():
		txt(self,"暂无联机战绩",Rect2(0,230,769,70),32,GOLD,MIDDLE,true)
		txt(self,"完成一场对战后，可以在这里查看各局得失",Rect2(0,315,769,57),23,FAINT,MIDDLE)
	for g in games:
		var item := row(rows,174)
		var tm := Time.get_datetime_dict_from_unix_time(int(g.ended)+int(Time.get_time_zone_from_system().bias)*60)
		var date := "%02d-%02d %02d:%02d" % [tm.month,tm.day,tm.hour,tm.minute]
		var kind := "扩展 · 不计分" if g.modded else "计分"
		txt(item,date+"　"+kind+(" · 提前结束" if g.early else " · 五局"),Rect2(22,10,533,50),25,GOLD)
		txt(item,"%+d 分"%g.delta,Rect2(556,9,172,53),30,JADE if g.delta>=0 else CORAL,RIGHT)
		txt(item,"、".join(g.players),Rect2(23,61,700,42),21,FAINT)
		var i := 0
		for hand in g.hands:
			var value := int(hand.delta[int(g.seat)])
			txt(item,"%d局  %+d" % [i+1,value],Rect2(23+i*143,112,143,43),22,JADE if value>=0 else CORAL)
			i += 1

func _ranking(entries: Array) -> void:
	var rows := column(self,Rect2(0,0,770,632))
	for i in entries.size():
		var entry: Dictionary = entries[i]
		var item := row(rows,88)
		btn(item,"",Rect2(0,0,746,88),hub.profile.bind(entry.name),"flat").accessibility_name = entry.name
		txt(item,str(i+1),Rect2(8,4,71,80),34,GOLD if i<3 else FAINT,MIDDLE,true)
		picture(item,Scenery.portrait(int(entry.avatar)),Rect2(92,10,68,68))
		txt(item,entry.name,Rect2(185,3,335,82),26)
		txt(item,"%+d 分"%entry.points,Rect2(535,3,191,82),26,JADE,RIGHT)
