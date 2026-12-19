extends "res://ui/menu_style.gd"

const Board = preload("res://ui/online_board.gd")
const Store = preload("res://game/local_store.gd")
const Hex = preload("res://game/local_hex.gd")
const PANEL_SIZE := Vector2(768,804)
var store := Store.new()
var session: Hex
var board: Board
var landscape := Summit.new()
var page := Control.new()
var panel: Control
var table_menu: Button
var blocker := Control.new()
var thinking: Label
var worker: Thread
var elapsed := 0.0
var enable_characters := false

func _ready() -> void:
	super()
	preload("res://game/augments.gd").load_mods()
	session = Hex.new(store)
	landscape.show_behind_parent = true
	add_child(landscape)
	add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blocker.mouse_filter = MOUSE_FILTER_STOP
	add_child(blocker)
	thinking = label(blocker,"人机思考中…",30,Ink.GOLD)
	thinking.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	thinking.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	thinking.add_theme_color_override("font_outline_color",Ink.SHADE)
	thinking.add_theme_constant_override("outline_size",10)
	blocker.hide()
	set_process(false)
	_reload()
	Phone.mount(self,_layout,_back)

func _layout() -> void:
	blocker.position = Phone.screen.position
	blocker.size = Phone.screen.size
	place(thinking,520-blocker.position.x,408-blocker.position.y,400,84)
	if is_instance_valid(board):
		if Phone.active:
			place(table_menu,Phone.bounds().end.x-168,9,141,72)
		else:
			place(table_menu,1268,861,120,35)
		board.refresh()
	elif is_instance_valid(panel):
		panel.scale = Vector2.ONE if Phone.active else Vector2.ONE*0.94
		panel.position = Vector2(32-Phone.extra*0.62,48) if Phone.active else Vector2(50,72)

func _clear() -> void:
	Phone.close_dialog(self)
	for child in page.get_children():
		page.remove_child(child)
		child.queue_free()
	board = null
	panel = null

func _reload() -> void:
	if worker != null:
		return
	session.load_room()
	_lobby()

func _lobby() -> void:
	_clear()
	landscape.show()
	panel = Control.new()
	panel.size = PANEL_SIZE
	panel.draw.connect(_draw_panel.bind(session.room))
	page.add_child(panel)
	_layout()
	place(label(panel,"海克斯房间",44,Ink.PAPER),50,39,230,74)
	place(button(panel,"返回主菜单",_menu),516,34,203,75)
	if session.room.is_empty():
		place(label(panel,session.error,26),50,325,670,70)
		place(button(panel,"重试",_reload),50,665,668,88)
		return
	var room := session.room
	var saved := room.has("resume_hand")
	if not saved:
		place(difficulty_button(panel,store.bot_level(),store.set_bot_level),287,34,205,75)
	var character := int(room.character) if saved else session.preferred_character
	var role_name := label(panel,"",26 if Phone.active else 23,Ink.JADE)
	role_name.name = "LocalCharacterName"
	role_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	place(role_name,288,148,115,58)
	if character:
		role_name.text = Board.Round.Characters.ROSTER[character].name
	role_name.visible = character!=0 and (saved or enable_characters)
	for member in room.members:
		var y: int = 148+member.seat*69
		var name_label := label(panel,member.name,31 if Phone.active else 28)
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		place(name_label,126,y,155 if not member.is_bot else 292,58)
		var status := "已就座" if member.is_bot else "本地积分  %d" % member.points
		if member.is_bot and saved:
			status = Board.Round.difficulty_name(room.bot_level)+" · 已就座"
		var detail := label(panel,status,27 if Phone.active else 23,Art.DIM if member.is_bot else Ink.GOLD)
		detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		detail.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		place(detail,405,y+3,301,56)
	var note := "前三局各选一张海克斯，已选能力保留到第五局。"
	var scoring := "五局结束后，总得分一次计入本地积分。"
	var caption := "开始五局对战"
	if saved:
		note = "已完成 %d / 5 局　·　待结算 %+d 分" % [room.completed,room.pending_points]
		scoring = "进度已保存，提前结束只结算已完成的局。"
		caption = ("查看第 %d 局结算" if room.between else "继续第 %d 局") % room.resume_hand
		if room.character:
			caption += " · "+role_name.text
	elif room.has("ended_hands"):
		note = "本场提前结束，已结算 %d 局，共 %+d 分。" % [room.ended_hands,room.net] if room.ended_hands else "本场已结束，未完成的小局不计分。"
	for i in range(2):
		var line := label(panel,note if i == 0 else scoring,26 if Phone.active else 23,Ink.PAPER if i == 0 else Art.DIM)
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		place(line,30,558+i*43,708,43)
	var start := button(panel,caption,_enter)
	start.add_theme_font_size_override("font_size",32)
	Ink.primary_button(start)
	place(start,301,675,417,86)
	if saved:
		place(button(panel,"提前结束",_confirm_end),50,675,226,86)
	else:
		var toggle := character_switch(panel,enable_characters,func(on):
			enable_characters = on
			role_name.visible = on)
		toggle.tooltip_text = "使用主菜单选定的角色，五局固定。可在主菜单点击头像切换。"
		place(toggle,50,675,226,86)

func _draw_panel(room: Dictionary) -> void:
	Ink.panel(panel,Rect2(Vector2.ZERO,PANEL_SIZE))
	Ink.rule(panel,Vector2(384,128),332,Ink.LINE)
	if room.is_empty():
		return
	for i in range(4):
		var p := Vector2(78,176+i*69)
		panel.draw_circle(p,24,Ink.CINNABAR if i == 0 else Ink.SHADE,true,-1,true)
		panel.draw_circle(p,24,Ink.GOLD if i == 0 else Ink.LINE,false,1.6,true)
		Art.centered(panel,heading,Rect2(p-Vector2(24,24),Vector2(48,48)),["一","二","三","四"][i],30,Ink.PAPER)
		if i < 3:
			panel.draw_line(p+Vector2(48,35),p+Vector2(628,35),Color(Art.LINE,0.65))
	Ink.rule(panel,Vector2(384,436),332,Ink.LINE)
	for i in range(5):
		var x := 108+138*i
		var ink := Ink.JADE if i < int(room.get("completed",0)) else Ink.GOLD
		Art.centered(panel,heading,Rect2(x-63,457,126,38),"第%d局" % (i+1),27,ink)
		for j in range(mini(i+1,3)):
			Ink.diamond(panel,Vector2(x+24*j-12*mini(i,2),518),8,ink)
		if i < 4:
			panel.draw_line(Vector2(x+57,477),Vector2(x+81,477),Ink.LINE,2,true)

func _enter() -> void:
	_run(session.enter.bind(enable_characters))

func _play(action: Dictionary) -> void:
	if not has_node("PhoneDialog"):
		_run(session.play.bind(action.duplicate(true),int(board.room.rev)))

# A single action can contain many bot turns or a full automatic listen sequence.
# The worker owns the referee until joined. Only the main thread touches controls.
func _run(operation: Callable) -> void:
	if worker != null:
		return
	worker = Thread.new()
	if worker.start(operation) != OK:
		worker = null
		_complete(operation.call())
		return
	elapsed = 0
	get_viewport().gui_release_focus()
	blocker.show()
	thinking.hide()
	set_process(true)

func _process(delta: float) -> void:
	elapsed += delta
	thinking.visible = elapsed > 0.35
	if worker.is_alive():
		return
	var ok = worker.wait_to_finish()
	worker = null
	blocker.hide()
	set_process(false)
	_complete(ok == true)

func _exit_tree() -> void:
	if worker != null:
		worker.wait_to_finish()

func _complete(ok: bool) -> void:
	if not ok:
		if is_instance_valid(board):
			board.retry_unconfirmed_pick()
		Phone.dialog(self,"操作未保存",session.error,[["重新载入",_reload]],"返回")
		return
	if session.room.status == "waiting":
		_lobby()
		return
	if not is_instance_valid(board):
		_clear()
		landscape.hide()
		board = Board.new()
		board.local_fans = store.scored_fans()
		board.room = session.room
		board.play.connect(_play)
		board.leave.connect(_reload)
		page.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		table_menu = button(page,"菜单" if Phone.active else "牌桌菜单",_table_menu)
		if not Phone.active:
			table_menu.add_theme_font_size_override("font_size",17)
			table_menu.custom_minimum_size.y = 35
		_layout()
	else:
		board.update_room(session.room)
	table_menu.visible = session.room.status != "finished"

func _menu() -> void:
	if worker == null:
		get_tree().change_scene_to_file("res://menu.tscn")

func _table_menu() -> void:
	if worker != null or (is_instance_valid(board.draft_panel) and board.draft_panel.selecting):
		return
	Phone.close_dialog(board)
	Phone.dialog(self,"牌桌菜单","对局已自动保存，暂离后可以从人机房间继续。",
		[["暂离牌桌",_reload],["提前结束对局",_confirm_end]],"继续对局")

func _confirm_end() -> void:
	Phone.dialog(self,"提前结束对局","只结算已完成的小局，未打完的局将丢弃。",
		[["结束对局",_run.bind(session.end_early)]],"取消")

func _back() -> void:
	if worker != null:
		return
	if not is_instance_valid(board):
		_menu()
	elif is_instance_valid(board.book):
		board.cancel_action()
	elif session.room.status == "finished":
		_reload()
	elif not board.cancel_action():
		_table_menu()

func _unhandled_key_input(event: InputEvent) -> void:
	if not Phone.active and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if not Phone.close_dialog(self):
			_back()
