extends "res://ui/teahouse/widgets.gd"

# Read-only river view. No player Board, private seat or room subscription.
const Tiles = preload("res://game/tiles.gd")
const Round = preload("res://game/round.gd")
const PHASE := {"characters":"选择角色","draft":"选择海克斯","play":"对局中","between":"本局结算"}
const WINDS := ["东","南","西","北"]
const STEP := Vector2(42,56)
var hub
var code := ""
var bot_level := 0
var revision := -1
var table := {}
var players := []
var info: Label
var status: Label
var reconnecting := false
var seats := []

func setup(host, target: Dictionary) -> void:
	hub = host
	code = target.code
	bot_level = int(target.get("bot_level",0))
	var w := size.x
	box(self,Rect2(Vector2.ZERO,size),Color("#061f22fa"))
	txt(self,"观战",Rect2(35,11,125,84),49,GOLD,LEFT,true)
	txt(self,target.title,Rect2(164,12,359,49),29,PAPER)
	txt(self,"# "+code,Rect2(166,59,230,36),22,FAINT)
	info = txt(self,"正在连接牌桌…",Rect2(525,18,w-776,72),27,JADE,MIDDLE)
	btn(self,"退出观战",Rect2(w-231,17,198,76),hub.close,"normal","back")
	status = txt(self,"只显示公开牌面，不能查看手牌或参与房间聊天",Rect2(25,size.y-62,w-50,53),24 if mobile else 21,FAINT,MIDDLE)
	var cell := Vector2((w-67)*0.5,(size.y-193)*0.5)
	for i in 4:
		var pos := Vector2(25+(cell.x+17)*(i%2),111+(cell.y+15)*floori(i/2.0))
		var panel := box(self,Rect2(pos,cell),Color("#10393a"))
		panel.draw.connect(_draw_seat.bind(panel,i))
		seats.append(panel)
	hub.wire.watch_update.connect(_sync)
	hub.wire.watch_error.connect(_failure)
	hub.wire.observe(code)

func _failure(reason: String, terminal: bool) -> void:
	if not is_inside_tree(): return
	if terminal:
		hub.close()
		hub.hint("本桌已结束或不再开放观战")
	else:
		reconnecting = true
		status.text = reason+"　·　正在重连"
		status.add_theme_color_override("font_color",CORAL)

func _nickname(p: Dictionary) -> String:
	return Round.bot_name(p.name,bot_level) if p.is_bot else p.name

func _sync(value: Dictionary) -> void:
	if not is_inside_tree() or value.code!=code: return
	if reconnecting:
		reconnecting = false
		status.add_theme_color_override("font_color",FAINT)
	if value.has("table"):
		revision = int(value.rev)
		table = value.table
		players = value.players
		var summary := "第 %d / %d 局　·　%s" % [table.number,table.total_hands,PHASE.get(table.stage,"对局中")]
		if table.stage=="play":
			summary += "　·　余 %d 张" % int(table.wall)
		info.text = summary
		for i in 4:
			var panel: Control = seats[i]
			var p: Dictionary = players[i]
			if panel.get_child_count()==0:
				var icon_area := Rect2(21,14,65,65)
				if p.is_bot: glyph(panel,"bots",icon_area)
				else: picture(panel,Scenery.portrait(int(p.avatar)),icon_area)
				var nickname := _nickname(p)
				txt(panel,nickname,Rect2(103,12,panel.size.x-330,46),27,PAPER).tooltip_text = nickname
			panel.queue_redraw()
	if table.is_empty(): return
	status.text = "仅展示公开牌面　·　暗杠以牌背表示　·　观众不能参与房间聊天"
	if table.stage=="play" and int(table.wildcard)>=0:
		status.text = "本局癞子　"+Tiles.title(int(table.wildcard))+"　　·　　"+status.text
	if table.stage=="between":
		var winner := int(table.winner)
		status.text = ("本局流局" if winner<0 else _nickname(players[winner])+" 胡牌")+"　·　等待牌友继续"

func _draw_seat(panel: Control, owner: int) -> void:
	if table.is_empty(): return
	var w := panel.size.x
	var active: bool = table.stage=="play" and int(table.turn)==owner
	var delta := ""
	if table.stage=="between":
		delta = "　%+d" % int(table.delta[owner])
	if active:
		panel.draw_rect(Rect2(Vector2.ZERO,panel.size).grow(-4),GOLD,false,2)
	var tint := GOLD if active else JADE
	Art.label(panel,font,Vector2(w-221,46),"%d 分%s" % [table.scores[owner],delta],26,tint,198,RIGHT)
	var seat_title := "座位 %d" % (owner+1)
	if table.has("dealer"):
		var dealer := int(table.dealer)
		seat_title = WINDS[posmod(owner-dealer,4)]+(" · 庄家" if owner==dealer else "家")
	if active: seat_title += "　·　当前回合"
	Art.label(panel,font,Vector2(104,79),seat_title,20,tint)
	if not table.has("rivers"):
		Art.centered(panel,heading,Rect2(0,119,w,92),PHASE.get(table.stage,"等待开局"),37,FAINT)
		return
	var melds: Array = table.melds[owner]
	var river: Array = table.rivers[owner]
	panel.draw_line(Vector2(21,94),Vector2(w-21,94),LINE,1.6)
	var cols := floori((w-38)/STEP.x)
	var limit := cols*3
	var start := maxi(0,river.size()-limit)
	var x := 19.0
	for i in range(start,river.size()):
		var n := i-start
		var tile := Rect2(x+STEP.x*(n%cols),105+floori(n/float(cols))*STEP.y,39,53)
		Art.face(panel,tile,int(river[i]))
		if owner==int(table.last_river_seat) and i==river.size()-1:
			panel.draw_rect(tile.grow(1),CORAL,false,3)
	if river.is_empty():
		Art.centered(panel,font,Rect2(0,136,w,82),"尚未出牌",24,FAINT)
	var h := panel.size.y
	var summary := "牌河 %d" % river.size()
	if start>0: summary += " · 近%d张" % limit
	Art.label(panel,font,Vector2(20,h-19),summary,20,FAINT)
	var tx := w-24.0
	for i in range(melds.size()-1,-1,-1):
		for j in range(melds[i].size()-1,-1,-1):
			tx -= 29.0
			var face := int(melds[i][j])
			var tile := Rect2(tx,h-49,28,38)
			if face<0: Art.back(panel,tile)
			else: Art.face(panel,tile,face)
		tx -= 8.0
