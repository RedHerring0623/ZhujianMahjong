extends SceneTree

const Menu = preload("res://menu.tscn")
const Store = preload("res://game/local_store.gd")
const Round = preload("res://game/round.gd")
const Cards = preload("res://game/augments.gd")
var store := Store.new(":memory:")
var failures := 0

func _initialize() -> void:
	# Inject one isolated database before each real scene's _ready.
	node_added.connect(func(node):
		if node.scene_file_path in ["res://menu.tscn","res://table.tscn","res://local_room.tscn"]:
			node.store = store)
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ",message)
		failures += 1

func _press(text: String) -> void:
	for b in current_scene.find_children("*","Button",true,false):
		if b.text == text and b.is_visible_in_tree() and not b.disabled:
			b.pressed.emit()
			return
	check(false,"missing button " + text)

func _run() -> void:
	var menu = Menu.instantiate()
	root.add_child(menu)
	current_scene = menu
	check(menu.balance.text.contains("player") and menu.balance.text.ends_with(" 0"),"new player shown")
	check(menu.settings_button.icon and not menu.has_node("BotDifficulty"),"gear replaces the home difficulty control")
	menu.settings_button.pressed.emit()
	check(menu.overlay.levels.get_pressed_button().text=="一般","original bots are the default")
	store._db.query("PRAGMA query_only=ON",[])
	menu.overlay.switches[Store.SKILLS].button_pressed = true
	check(menu.overlay.has_node("PhoneDialog") and not menu.overlay.switches[Store.SKILLS].button_pressed,"a failed write rolls back the switch")
	menu._back()
	menu.overlay.levels.get_buttons()[1].button_pressed = true
	_press("困难")
	check(menu.overlay.has_node("PhoneDialog") and menu.overlay.levels.get_pressed_button().text=="一般","restore the saved difficulty after a failed write")
	menu._back()
	store._db.query("PRAGMA query_only=OFF",[])
	_press("困难")
	menu.overlay.switches[Store.SKILLS].button_pressed = true
	menu.overlay.switches[Store.VOICES].button_pressed = false
	check(store.bot_level()==1 and store.enabled(Store.SKILLS) and not store.enabled(Store.VOICES),"save all three local choices")
	_press("返回主菜单")
	await process_frame
	var version: String = ProjectSettings.get_setting("application/config/version")
	check(not version.is_empty() and menu.version_label.text == version and menu.version_label.is_visible_in_tree(),"menu shows the project version")
	menu.character_button.pressed.emit()
	menu.overlay.cards[3].pressed.emit()
	menu.overlay.confirm.pressed.emit()
	await process_frame
	_press("人机对战(标准)")
	await scene_changed
	var table = current_scene
	check(table.scene_file_path == "res://table.tscn" and table.game.augment == Cards.Id.NONE,"standard opens original table")
	table.set_process(false)
	table.motion.reset()
	var game: Round = table.game
	check(game.hard_bot(1) and game.hard_bot(2) and game.hard_bot(3),"all three standard bots use the menu choice")
	check(game.characters==[0,0,0,0],"the menu preference does not enable roles in standard mode")
	check(table._seat_title(1)=="右家·困难","show difficulty on standard seat labels")
	game.wildcard = 33
	game.turn = 0
	game.opening_draw = false
	game.flowers[0] = []
	game.drawn = 30
	game.hands[0] = [0,0,0,3,3,3,10,10,10,25,25,25,30,30]
	table._refresh()
	_press("自摸胡牌")
	check(table.settlement.seat_titles[2]=="对家·困难" and not table.voice.player,"silent standard result, original levels")
	var points: int = game.scores[0]
	check(points > 0 and store.profile().points == points,"real win is immediately persistent")
	_press("主菜单")
	await scene_changed
	check(current_scene.balance.text.ends_with(str(points)),"balance refreshed without visiting payments")
	check(current_scene.character==3,"the main menu restores the selected portrait")
	_press("人机对战(海克斯)")
	await scene_changed
	check(current_scene.scene_file_path == "res://local_room.tscn" and current_scene.session.room.members[0].points == points,"hex uses the same account")
	check(current_scene.session.preferred_character==3,"the hex room reads the same choice")
	check(not current_scene.panel.has_node("BotDifficulty") and _has_text(current_scene.panel,"人机 3·困难"),"show the shared difficulty on names only")
	check(current_scene.session.room.character==3,"skill setting applies to a fresh hex room")
	_press("返回主菜单")
	await scene_changed
	_press("设置")
	check(current_scene.overlay.levels.get_pressed_button().text=="困难","settings reopen with the current level")
	_press("一般")
	_press("返回主菜单")
	await process_frame
	_add_records()
	_press("本地战绩")
	await process_frame
	var view = current_scene.overlay
	check(view.account.matches == 8 and view.records.size()==6,"paginated history")
	check(view.records[0].mode == Store.HEX and view.records[0].hand_count == 5,"latest full match first")
	_press("第 5 局\n-8 分")
	await process_frame
	check(view.hand_index == 4 and _has_text(view,"便携锻炉"),"inspect fifth-hand powers")
	_press("下一页")
	await process_frame
	check(view.page == 1 and view.records.size()==2 and view.hand_index == 0,"older records remain reachable")
	for entry in view.find_children("*","Button",false,false):
		if entry.accessibility_name.contains("标准") and entry.accessibility_name.contains("+%d 分" % points):
			entry.pressed.emit()
			break
	await process_frame
	check(view.selected == 1 and _has_text(view,"四暗刻"),"read real fan breakdown")
	check(_has_text(view,"人机难度　困难"),"history retains the played level")
	_press("上一页")
	_press("返回主菜单")
	await process_frame
	check(current_scene.overlay == null and current_scene.balance.text.ends_with(str(store.profile().points)),"close history and refresh account")
	print("Menu and local history: %d failures." % failures)
	quit(1 if failures else 0)

func _has_text(view: Control, text: String) -> bool:
	return view.find_children("*","Label",true,false).any(func(l): return l.text.contains(text))

func _add_records() -> void:
	var game := Round.new()
	for i in range(6):
		game.start_hand()
		game.wall.clear()
		game._draw(0)
		store.settle_standard("draw-%d" % i,Store.hand_record(game))
	game = Round.new()
	var hands := []
	for i in range(5):
		game.start_hand()
		game.augment_pools[0] = [Cards.Id.ONES,Cards.Id.FORGE,Cards.Id.CHEF].slice(0,mini(3,i+1))
		game.turn = 2
		game.offered = 30
		game.wildcard = 33
		game.hands[1] = [0,0,0,3,3,3,10,10,10,25,25,25,30,30]
		game._finish_win(1,2,{"fan":8,"details":{"花龙":8}})
		hands.append(Store.hand_record(game))
	store.save_hex("full",0,"fixture")
	store.settle_hex("full",1,hands)
