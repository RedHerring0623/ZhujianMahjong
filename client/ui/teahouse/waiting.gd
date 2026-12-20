extends "res://ui/teahouse/widgets.gd"

const Round = preload("res://game/round.gd")
const READY_SOUND := preload("res://assets/audio/pung_land.wav")
var hub
var previous := {}
var slots := []
var controls: Control
var details: Control

func setup(host) -> void:
	hub = host
	# Match the single cropped painting. Keep touch targets in the safe area.
	var zoom := maxf(Phone.screen.size.x/1440,Phone.screen.size.y/900) if mobile else 1.0
	var center := 720-209*zoom
	var right := minf(720+113*zoom,833+Phone.extra)
	var left := maxf(720-529*zoom,170-Phone.extra)
	for point in [Vector2(center,450+minf(218,166*zoom)),Vector2(right,453),
			Vector2(center,450-minf(235,190*zoom)),Vector2(left,453)]:
		var slot := Control.new()
		position_at(self,slot,Rect2(point-Vector2(147,65),Vector2(294,130)))
		slots.append(slot)
	details = Control.new()
	position_at(self,details,Rect2(center-166,332,333,211))
	controls = box(self,Rect2(39,747,1362,111),Color("#082729f5"))
	sync()

func sync() -> void:
	var r: Dictionary = hub.room
	if previous==r:
		return
	var someone_ready := false
	var people := {}
	var ready := 0
	var host: bool = r.seat==r.host_seat
	for p in r.members:
		people[posmod(int(p.seat)-int(r.seat),4)] = p
		if p.ready:
			ready += 1
	for i in 4:
		var spot: Control = slots[i]
		var player: Dictionary = people.get(i,{})
		var mark := {"player":player,"host":r.host_seat,"my_seat":r.seat,"level":r.bot_level}
		if spot.get_meta("current",{})==mark:
			continue
		var last: Dictionary = spot.get_meta("current",{}).get("player",{})
		spot.set_meta("current",mark)
		wipe(spot)
		if player.is_empty():
			_open_seat(spot,host)
		else:
			_occupied(spot,player,r)
			if last.get("name","")!=player.name or (not last.get("ready",false) and player.ready):
				if not previous.is_empty():
					animate_open(spot.get_child(0))
					someone_ready = true
	if someone_ready:
		Ink.cue(self,READY_SOUND,-15)
	wipe(details)
	var count: int = r.members.size()
	var status := "已就绪" if ready==4 else ("等待准备" if count==4 else "静候入座")
	txt(details,status,Rect2(0,4,333,71),50,GOLD,MIDDLE,true)
	txt(details,"%d / 4 席　·　%d 已就绪" % [count,ready],Rect2(0,79,333,39),25 if mobile else 22,PAPER,MIDDLE)
	var mode := "扩展房 · 不计分" if r.has("modset") else "五局海克斯 · 计分"
	txt(details,mode,Rect2(0,128,333,36),24 if mobile else 21,GOLD,MIDDLE)
	var rules := ("角色开启" if r.characters else "角色关闭")+"　"+("困难" if r.bot_level else "一般")+"人机"
	txt(details,rules,Rect2(0,164,333,36),23 if mobile else 20,FAINT,MIDDLE)
	wipe(controls)
	btn(controls,"离开",Rect2(22,18,134,76),hub.leave_room,"normal","exit")
	if host:
		btn(controls,"设置",Rect2(168,18,131,76),hub.edit,"normal","gear")
		btn(controls,"解散",Rect2(311,18,124,76),hub.confirm_disband,"danger")
		btn(controls,"添加人机",Rect2(451,18,176,76),hub.act.bind("add_bot"),"normal","bots").disabled = count==4
		if not r.private:
			btn(controls,"招募牌友",Rect2(640,18,174,76),hub.wire.recruit.bind(r.code),"normal","flag").disabled = count==4
		var start := btn(controls,"开始五局对战",Rect2(1044,18,295,76),hub.act.bind("start"),"gold","play",29 if mobile else 25)
		var online: bool = r.members.all(func(p): return p.online)
		start.disabled = ready!=4 or not online
		start.tooltip_text = "四人就座且全部准备后可以开局" if online else "等待离线玩家重新连接"
	else:
		var mine: bool = people[0].ready
		var message := "等待房主开局" if mine else "确认桌上玩法后，请点击准备"
		if r.get("auto_play",false):
			message = "离线满 90 秒由人机代打，重连后自动接手"
		txt(controls,message,Rect2(190,18,620,76),28 if mobile else 24,GOLD)
		btn(controls,"取消准备" if mine else "准备",Rect2(1044,18,295,76),hub.act.bind("ready",{"ready":not mine}),"normal" if mine else "gold","ready",30)
	btn(controls,"邀请好友",Rect2(829,18,196,76),hub.invite,"normal","friends").disabled = count==4
	previous = r

func _open_seat(spot: Control, host: bool) -> void:
	var pad := box(spot,Rect2(17,12,260,106),Color("#08272bda"))
	btn(pad,"空位 · 邀请",Rect2(7,7,246,92),hub.empty_seat.bind(host),"flat","add",28 if mobile else 24)

func _occupied(spot: Control, p: Dictionary, r: Dictionary) -> void:
	var mine: bool = p.seat==r.seat
	var is_host: bool = p.seat==r.host_seat
	var pad := box(spot,Rect2(0,0,294,130),Color("#174140fa") if mine else Color("#09282afa"))
	var button := btn(pad,"",Rect2(5,5,284,120),hub.seat_actions.bind(p),"flat")
	var nickname: String = Round.bot_name(p.name,int(r.bot_level)) if p.is_bot else p.name
	button.tooltip_text = nickname
	button.accessibility_name = nickname+"的座位"
	if p.is_bot:
		glyph(pad,"bots",Rect2(16,22,81,82),GOLD)
	else:
		picture(pad,Scenery.portrait(int(p.avatar)),Rect2(13,20,84,84))
	txt(pad,nickname,Rect2(105,25 if p.is_bot else 10,177,40),26 if mobile else 23,PAPER)
	if not p.is_bot:
		txt(pad,"%d 分" % p.points+(" · 我" if mine else ""),Rect2(105,49,177,33),21 if mobile else 18,FAINT)
	var status := "房主" if is_host else ("已准备" if p.ready else "未准备")
	var tint := GOLD if is_host else (JADE if p.ready else FAINT)
	if not p.online:
		status += " · 离线"
		tint = CORAL
	glyph(pad,"crown" if is_host else ("ready" if p.ready else "cup"),Rect2(100,82,31,32),tint)
	txt(pad,status,Rect2(134,81,152,34),22 if mobile else 19,tint)
