extends "res://ui/teahouse/widgets.gd"

const FILTERS := ["全部","可加入","好友房","无密码"]
const MODES := ["全部玩法","普通房","扩展房"]
var hub
var wire
var search: LineEdit
var rows: VBoxContainer
var counter: Label
var filters := []
var active_filter := 0
var mode := 0
var mode_button: Button

func setup(host) -> void:
	hub = host
	wire = hub.wire
	var w := size.x
	box(self,Rect2(Vector2.ZERO,size))
	var y := 20
	var x := 22.0
	for i in FILTERS.size():
		var width := (138 if mobile else 101) if i else (100 if mobile else 75)
		var b := btn(self,FILTERS[i],Rect2(x,y,width,hit),_filter.bind(i),"flat")
		filters.append(b)
		x += width+5
	var mw := 181 if mobile else 137
	mode_button = btn(self,MODES[0],Rect2(x+9,y,mw,hit),_mode,"normal","sort",24 if mobile else 18)
	x += mw+29
	search = field(self,"房主、房名或房间号",Rect2(x,y,w-x-36-hit,hit),20)
	search.text_changed.connect(func(_v): refresh())
	btn(self,"",Rect2(w-hit-22,y,hit,hit),wire.refresh_rooms,"normal","refresh").tooltip_text = "刷新房间"
	var foot := size.y-hit-25
	rows = column(self,Rect2(22,y+hit+16,w-44,foot-y-hit-33),7)
	var action_w := 247 if mobile else 188
	btn(self,"创建房间",Rect2(22,foot,action_w,hit+4),hub.create,"gold","plus")
	btn(self,"快速加入",Rect2(36+action_w,foot,action_w,hit+4),_quick,"normal","quick")
	btn(self,"房间码加入",Rect2(50+2*action_w,foot,action_w,hit+4),hub.join_code,"normal","pin")
	counter = txt(self,"",Rect2(w-254,foot,229,hit+3),24 if mobile else 18,FAINT,RIGHT)
	wire.directory_changed.connect(refresh)
	_filter(0)

func _quick() -> void:
	hub.request("quick",{"modded":mode==2})

func _filter(index: int) -> void:
	active_filter = index
	for i in filters.size():
		button_style(filters[i],"selected" if index==i else "flat")
	refresh()

func _mode() -> void:
	mode = (mode+1)%MODES.size()
	mode_button.text = MODES[mode]
	refresh()

static func available(r: Dictionary) -> bool:
	return r.status=="waiting" and int(r.taken)<4 and bool(r.compatible) and not r.removed

static func features(r: Dictionary) -> String:
	var spectate := bool(r.get("allow_watch",false))
	if r.get("auto_play",false):
		return "观战 · 90秒托管" if spectate else "离线90秒托管"
	return "允许观战" if spectate else ""

static func watchable(r: Dictionary) -> bool:
	return r.status=="playing" and r.get("allow_watch",false) and not r.locked and not r.removed

static func status(r: Dictionary) -> String:
	if r.status=="playing":
		return "第 %d / 5 局" % maxi(1,int(r.hand))
	if r.removed: return "暂不可入"
	if not r.compatible: return "扩展不符"
	if int(r.taken)>=4: return "已满员"
	if not r.online: return "房主离线"
	return "等待中"

func refresh() -> void:
	if not is_inside_tree():
		return
	var scroll: ScrollContainer = rows.get_parent()
	var saved := scroll.scroll_vertical
	wipe(rows)
	var query := search.text.strip_edges()
	var n := 0
	var joinable := 0
	for r in wire.rooms:
		if active_filter==1 and not available(r): continue
		if active_filter==2 and not r.friend: continue
		if active_filter==3 and r.locked: continue
		if mode!=0 and bool(r.modded)!=(mode==2): continue
		if not query.is_empty() and (r.title+" "+r.host+" "+r.code).findn(query)<0: continue
		_room(r)
		if available(r): joinable += 1
		n += 1
	counter.text = "可加入 %d　·　显示 %d" % [joinable,n] if wire.listed else "正在连接…"
	if n==0:
		var w := scroll.size.x-12
		var h := scroll.size.y-5
		var empty := row(rows,h,Color("#0c25298c"))
		var no_rooms: bool = wire.rooms.is_empty()
		var title := "还没有牌局，来开第一桌吧" if no_rooms else "没有符合条件的牌局"
		var sub := "开房后可以邀请好友，或向全服招募牌友" if no_rooms else "试试其他筛选条件，私人房请用房间码加入"
		if not wire.listed:
			title = "正在查看茶楼里的牌局…"
			sub = ""
		glyph(empty,"cup",Rect2(w*0.5-39,h*0.5-99,78,78))
		txt(empty,title,Rect2(0,h*0.5-12,w,61),36 if mobile else 31,GOLD,MIDDLE,true)
		txt(empty,sub,Rect2(0,h*0.5+53,w,42),25 if mobile else 19,FAINT,MIDDLE)
	scroll.set_deferred("scroll_vertical",saved)

func _room(r: Dictionary) -> void:
	var w: float = rows.get_parent().size.x-16
	var h := 105 if mobile else 84
	var line := row(rows,h)
	var unit := w/878.0
	# The first region opens the full untruncated room summary.
	var open := btn(line,"",Rect2(0,0,w-129,h),hub.room_details.bind(r),"flat")
	open.accessibility_name = "查看 "+r.title
	open.tooltip_text = r.title+"　房主 "+r.host
	var left := h+5
	picture(line,Scenery.portrait(int(r.avatar)),Rect2(10,9,h-18,h-18))
	txt(line,r.title,Rect2(left,5,269*unit-left,h*0.49),28 if mobile else 23,PAPER)
	txt(line,"房主  "+r.host,Rect2(left,h*0.49,269*unit-left,h*0.43),23 if mobile else 17,JADE if r.friend else FAINT)
	txt(line,"# "+r.code,Rect2(278*unit,6,155*unit,h*0.48),25 if mobile else 20,GOLD)
	var mode_name := "扩展 · 不计分" if r.modded else "普通 · 计分"
	txt(line,mode_name,Rect2(278*unit,h*0.49,160*unit,h*0.42),22 if mobile else 17,FAINT)
	txt(line,"%d / 4" % r.taken,Rect2(431*unit,6,108*unit,h*0.48),27 if mobile else 21,PAPER,MIDDLE)
	var bots := "%d 名人机" % r.bots if r.bots else "全真人"
	txt(line,bots,Rect2(431*unit,h*0.49,108*unit,h*0.42),22 if mobile else 17,FAINT,MIDDLE)
	txt(line,status(r),Rect2(547*unit,6,175*unit,h*0.48),26 if mobile else 21,JADE if available(r) and r.online else FAINT,MIDDLE)
	var note := features(r)
	if not note: note = "开启角色" if r.characters else "关闭角色"
	txt(line,note,Rect2(547*unit,h*0.49,175*unit,h*0.42),22 if mobile else 17,FAINT,MIDDLE)
	var join := available(r)
	if watchable(r):
		btn(line,"观战",Rect2(w-124,(h-hit)/2.0,117,hit),hub.watch.bind(r),"normal","tiles")
		return
	var action: Callable = hub.join.bind(r.code,bool(r.locked)) if join else hub.room_details.bind(r)
	btn(line,"加入" if join else "详情",Rect2(w-124,(h-hit)/2.0,117,hit),action,"selected" if join else "normal","lock" if r.locked else "")
