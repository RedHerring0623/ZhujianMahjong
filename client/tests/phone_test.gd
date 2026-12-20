extends SceneTree

const Phone = preload("res://ui/phone.gd")
const Menu = preload("res://menu.tscn")
const LocalRoom = preload("res://local_room.tscn")
const Online = preload("res://online.tscn")
const Table = preload("res://table.tscn")
const Layout = preload("res://ui/table_layout.gd")
const HandTile = preload("res://ui/hand_tile.gd")
const Round = preload("res://game/round.gd")
const Cards = preload("res://game/augments.gd")
const Stargaze = preload("res://ui/stargaze.gd")
const Choice = preload("res://ui/augment_choice.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func _settle() -> void:
	for i in range(4):
		await process_frame

func _button(parent: Node, caption: String) -> Button:
	for node in parent.find_children("*","Button",true,false):
		if node.text == caption:
			return node
	return null

func _tap(target: Control) -> void:
	check(target!=null,"missing touch target")
	if target:
		_tap_at(target.get_global_rect().get_center())

func _tap_at(point: Vector2) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event,true)

func _tiles(board) -> Array:
	return board.controls.get_children().filter(func(c): return c is HandTile)

func _controls_fit(page: Control) -> void:
	var area := Phone.bounds().grow(2)
	var local := page.get_global_transform().affine_inverse()
	for item in page.find_children("*","Control",true,false):
		if not (item is BaseButton or item is LineEdit) or not item.is_visible_in_tree():
			continue
		if item.get_parent() is LineEdit:
			continue
		var rect: Rect2 = local*item.get_global_transform()*Rect2(Vector2.ZERO,item.size)
		check(area.encloses(rect),"control outside safe area: %s %s, %s" % [item,rect,area])
		check(rect.size.y>=70,"undersized control: %s %s" % [item,rect])

func _capture(label: String) -> void:
	if DisplayServer.get_name() == "headless" or not OS.get_cmdline_user_args().has("--captures"):
		return
	await RenderingServer.frame_post_draw
	var folder := ProjectSettings.globalize_path("res://../build/mobile-qa/")
	DirAccess.make_dir_recursive_absolute(folder)
	root.get_texture().get_image().save_png(folder+label+"-%d.png" % root.size.x)

func _pages() -> void:
	set_meta("title_shown",true)
	var menu := Menu.instantiate()
	menu.store = menu.Store.new(":memory:")
	root.add_child(menu)
	await _settle()
	_controls_fit(menu)
	check(menu.version_label.is_visible_in_tree() and Phone.bounds().encloses(menu.version_label.get_rect()),"version inside the safe area")
	var standard := _button(menu,"人机对战(标准)")
	var hex := _button(menu,"人机对战(海克斯)")
	check(standard.visible and hex.visible and not standard.get_global_rect().intersects(hex.get_global_rect()),"separate bot modes")
	await _capture("menu")
	check(not menu.settings_button.get_rect().intersects(menu.catalog_button.get_rect()),"separate gear control")
	_tap(menu.voice_button)
	await _settle()
	_controls_fit(menu)
	_tap(menu.overlay.portraits[5])
	_tap(menu.overlay.tabs[2])
	_controls_fit(menu)
	_tap(menu.overlay.rows[14])
	check(menu.overlay.speaker.player.stream.resource_path.ends_with("AM15.mp3"),"play a specific Japanese take")
	_tap(menu.overlay.tabs[5])
	_tap(menu.overlay.suits[3])
	_controls_fit(menu)
	_tap(menu.overlay.rows[63])
	check(menu.overlay.speaker.player.stream.resource_path.ends_with("AMP34.mp3"),"white dragon on phone")
	_tap(_button(menu.overlay,"返回主菜单"))
	await _settle()
	check(menu.overlay==null and menu.character==2,"auditions leave the local character unchanged")
	_tap(menu.settings_button)
	await _settle()
	_controls_fit(menu)
	_tap(_button(menu,"困难"))
	_tap(menu.overlay.switches[menu.Store.SKILLS])
	_tap(menu.overlay.switches[menu.Store.VOICES])
	await _settle()
	check(menu.overlay.levels.get_pressed_button().text=="困难" and menu.store.bot_level()==1,"choose a difficulty by touch")
	check(menu.store.enabled(menu.Store.SKILLS) and not menu.store.enabled(menu.Store.VOICES),"toggle skills and speech independently")
	await _capture("settings")
	_tap(menu.overlay.scenery_button)
	await _settle()
	_controls_fit(menu)
	_tap(_button(menu.overlay.picker,"返回设置"))
	await _settle()
	check(menu.overlay.panel.visible and menu.overlay.levels.get_pressed_button().text=="困难","return to settings")
	_tap(_button(menu.overlay,"返回主菜单"))
	await _settle()
	_tap(menu.character_button)
	await _settle()
	_controls_fit(menu)
	_tap(menu.overlay.cards[3])
	_tap(menu.overlay.confirm)
	await _settle()
	check(menu.overlay==null and menu.character==3,"tap the profile to switch the local character")
	_tap(menu.character_button)
	await _settle()
	check(menu.overlay.selected==3 and menu.overlay.confirm.disabled,"reopen with the saved character")
	_tap(_button(menu.overlay,"返回主菜单"))
	await _settle()
	_tap(_button(menu,"番型表"))
	await _settle()
	check(menu.overlay.matches.size()==81,"menu fan guide")
	_tap(_button(menu.overlay,"按类型"))
	_controls_fit(menu)
	_tap(_button(menu.overlay,"返回菜单"))
	await _settle()
	await _history(menu)
	await _catalog(menu)
	_button(menu,"番型鉴赏").pressed.emit()
	await _settle()
	_controls_fit(menu)
	check(menu.overlay.cards.size()==7,"all seven films available")
	await _capture("gallery")
	menu._back()
	await _settle()
	check(menu.overlay==null and _button(menu,"人机对战(标准)").visible,"return from gallery")
	menu.free()
	await _local_room()
	var online := Online.instantiate()
	root.add_child(online)
	online.interval.stop()
	await _settle()
	_controls_fit(online)
	check(online.find_children("*","CheckBox",true,false).is_empty(),"no Windows credential store on a phone")
	await _capture("login")
	_button(online,"使用邀请码注册").pressed.emit()
	await _settle()
	var fields := online.find_children("*","LineEdit",true,false)
	check(fields.size()==3 and fields[1].secret,"registration and password input")
	_controls_fit(online)
	await _capture("register")
	online._back()
	check(not online.registering,"back to login")
	online.data = {"user":{"name":"青竹","points":-120},"friends":[{"name":"看竹","points":320,
		"accepted":false,"outgoing":false}],"room":null,"challenges":[]}
	online.render()
	await _settle()
	_controls_fit(online)
	check(online.find_children("*","LineEdit",true,false)[0].virtual_keyboard_type == LineEdit.KEYBOARD_TYPE_NUMBER,"numeric room code")
	await _capture("lobby")
	online.data.room = {"code":"123456","seat":0,"host_seat":0,"members":[]}
	online.data.bot_level_api = 1
	online.data.character_api = 1
	for i in range(4):
		online.data.room.members.append({"name":"青竹" if i==0 else "人机 %d" % i,"seat":i,"is_bot":i>0,"points":-120})
	online.render()
	await _settle()
	_controls_fit(online)
	check(not _button(online,"开始五局对战").disabled,"start with three bots")
	check(online.page.find_child("BotDifficulty",true,false)!=null,"phone host can set the room level")
	await _capture("room")
	online._back()
	await _settle()
	check(online.has_node("PhoneDialog"),"back from a room needs confirmation")
	_button(online,"留在房间").pressed.emit()
	check(not online.has_node("PhoneDialog"),"cancel preserves the room")
	await _online_table(online)
	online.free()
	await process_frame

func _history(menu) -> void:
	_tap(menu.history_button)
	await _settle()
	check(menu.overlay.records.is_empty(),"empty local history")
	_tap(_button(menu.overlay,"返回主菜单"))
	await _settle()
	var game := Round.new()
	var hands := []
	for i in range(5):
		game.start_hand()
		game.wall.clear()
		game._draw(0)
		game.augment_pools[0] = [Cards.Id.CHEF,Cards.Id.REFORGE,Cards.Id.PANDORA].slice(0,mini(i+1,3))
		hands.append(menu.Store.hand_record(game))
	menu.store.save_hex("fixture",0,"test")
	menu.store.settle_hex("fixture",1,hands)
	_tap(menu.history_button)
	await _settle()
	_controls_fit(menu)
	_tap(_button(menu.overlay,"第 5 局\n0 分"))
	await _settle()
	check(menu.overlay.hand_index == 4,"read the last hand by touch")
	await _capture("local-history")
	menu._back()
	await _settle()
	check(menu.overlay == null and menu.balance.visible,"mobile back leaves the record viewer")

func _catalog(menu) -> void:
	_tap(menu.catalog_button)
	await _settle()
	var gallery = menu.overlay
	_controls_fit(gallery)
	check(gallery.ids == Cards.CARDS.keys() and gallery.entries.get_child_count() == 15,"15 thumbnails on the first page")
	await _capture("catalog")
	_tap(gallery.entries.get_child(14))
	await _settle()
	_controls_fit(gallery)
	var card = gallery.preview
	check(gallery.detail.visible and card.card_id == gallery.ids[14],"open the tapped thumbnail")
	check(card.disabled and card.scale.x > 1 and card.accessibility_description == Cards.rule(card.card_id),"read-only enlarged card with rules")
	check(gallery.find_children("*","LineEdit",true,false)==[gallery.search] and gallery.detail.find_children("*","LineEdit",true,false).is_empty(),"search only, no in-game card editing")
	await _capture("catalog-detail")
	_tap(gallery.next_card)
	check(card.card_id == gallery.ids[15],"browse across the page boundary")
	menu._back()
	check(menu.overlay == gallery and not gallery.detail.visible and gallery.page == 1,"Back returns to the previewed card's page")
	check(gallery.entries.get_child(0).card_id == gallery.ids[15],"second page starts at the right card")
	_tap(gallery.previous)
	check(gallery.page == 0,"return to first page")
	_tap(gallery.next)
	check(gallery.page == 1,"page through augment catalog")
	_tap(gallery.filters[2])
	check(gallery.page == 0 and gallery.ids.all(func(id): return Cards.CARDS[id].tier == Cards.Tier.GOLD),"gold filter")
	_tap(gallery.entries.get_child(0))
	check(gallery.previous_card.disabled and card.card_id == gallery.ids[0],"preview follows filtered order")
	_tap(gallery.filters[1])
	check(not gallery.detail.visible and gallery.category == 2,"tapping the backdrop dismisses without changing filters")
	_tap(gallery.entries.get_child(0))
	_tap(_button(gallery,"返回图鉴"))
	check(menu.overlay == gallery and not gallery.detail.visible,"return button closes only the preview")
	_tap(gallery.search)
	gallery.search.text = "鹊桥"
	gallery.search.text_changed.emit(gallery.search.text)
	check(gallery.ids==[Cards.Id.MAGPIE_PAIRS] and gallery.search.has_focus(),"search within a tier without losing focus")
	_tap(gallery.filters[1])
	check(gallery.ids.is_empty() and gallery.previous.disabled and gallery.next.disabled,"keep search when changing tiers")
	_tap(gallery.filters[0])
	gallery.search.text = "#100"
	gallery.search.text_changed.emit(gallery.search.text)
	_tap(gallery.entries.get_child(0))
	check(card.card_id==Cards.Id.STAR_SWAP and gallery.caption.text.contains("#100"),"search exact number and open correct preview")
	_tap(_button(gallery,"返回图鉴"))
	gallery.search.clear()
	check(gallery.ids==Cards.CARDS.keys(),"clear restores full gallery")
	_tap(gallery.filters[4])
	if Cards.packs.is_empty():
		check(gallery.entries.get_child_count() == 0 and gallery.previous.disabled and gallery.next.disabled,"empty extension page")
	menu._back()
	await _settle()
	check(menu.overlay == null,"Back from the grid returns to the menu")

func _local_room() -> void:
	var page = LocalRoom.instantiate()
	page.store = page.Store.new(":memory:")
	page.store.set_bot_level(1)
	root.add_child(page)
	await _settle()
	_controls_fit(page)
	await _capture("local-room")
	check(not page.panel.has_node("BotDifficulty") and page.find_children("*","Label",true,false).any(func(l):return l.text=="人机 2·困难"),"phone room shows difficulty beside bot name")
	_tap(_button(page,"开始五局对战"))
	while page.worker != null:
		await process_frame
	await _settle()
	_controls_fit(page)
	check(page.board.g.offers.size() == 3 and page.board.g.ready == 3,"offline mobile draft")
	check(page.board.room.game.bot_levels==[1,1,1,1],"phone room draft keeps the selected level")
	_tap(page.table_menu)
	await _settle()
	_tap(_button(page,"暂离牌桌"))
	await _settle()
	_controls_fit(page)
	check(page.board == null and _button(page,"继续第 1 局") != null,"offline mobile resume button")
	_tap(_button(page,"提前结束"))
	_tap(_button(page,"结束对局"))
	while page.worker != null:
		await process_frame
	check(_button(page,"开始五局对战") != null and page.store.profile().matches == 0,"mobile end before first hand")
	page.free()
	await process_frame

func _online_table(online) -> void:
	var cards := [Cards.Id.PANDORA,Cards.Id.CHEF,Cards.Id.COPY]
	var game := {"stage":"play","number":3,"total_hands":5,"seat":0,"dealer":2,"actor":0,"events":[],
		"phase":Round.Phase.DISCARD,"hand":[1,2,9,10,11,18,19,20,27,27,27,31,31,28],"bench":[-1,-1],
		"locks":[],"claims":[],"kongs":[],"cards":cards,"seat_cards":[cards,cards,cards,cards],
		"wall":31,"drawn":28,"wildcard":33,"scores":[115,-115,0,0],"last":"人机 3 打出七万",
		"counts":[14,13,13,13],"revealed":[[],[],range(13),[]],"flowers":[[],[],[],[]],
		"rivers":[range(12),range(13),range(14),range(15)],"melds":[[],[],[],[]],
		"last_river_seat":3,"win":false,"meld_discard":false,"listen_discards":[[28]]}
	online.data.room.merge({"game":game,"rev":1,"can_end_match":true})
	online.data = JSON.parse_string(JSON.stringify(online.data))
	online.render()
	await _settle()
	var board = online.board
	_controls_fit(online)
	await _capture("online-table")
	_tap(board.badges[2])
	await _settle()
	check(board.has_node("PhoneDialog"),"tap a badge to inspect the public cards")
	await _capture("badges")
	online._back()
	check(not board.has_node("PhoneDialog"),"return to the same table")
	_tap(board.item_bar.toggle)
	_tap(_tiles(board)[2])
	await _settle()
	_controls_fit(online)
	check(board.item_bar.suits.visible,"choose a suit by touch")
	check(not board.controls.get_node("Actions").visible and board.item_bar.position.y>628,"suit picker replaces actions below the rivers")
	await _capture("items")
	online._back()
	await _settle()
	_tap(_button(board,"切换道具"))
	await _settle()
	check(board.selected_item==Cards.Id.COPY,"cycle items without opening a desktop dropdown")
	_tap(_tiles(board)[2])
	online.render()
	check(_tiles(board)[2].armed,"a repeated poll preserves the selected copy")
	online.token = "test-session"
	online.pending = "state"
	online._response(HTTPRequest.RESULT_CANT_CONNECT,0,PackedStringArray(),PackedByteArray())
	await _settle()
	var banner: Rect2 = online.notice.get_rect()
	check(online.notice.text.contains("重连") and banner.end.y<=90 and banner.end.x<board.badges[0].position.x,
		"reconnect message fits between the wildcard and the badge, away from the hand")
	await _capture("reconnect")
	online.pending = "state"
	online._response(HTTPRequest.RESULT_SUCCESS,200,PackedStringArray(),JSON.stringify(online.data).to_utf8_buffer())
	check(online.notice.text.is_empty() and _tiles(board)[2].armed,"reconnected poll keeps the selected tile")
	online.token = ""
	online._back()
	_tap(online.end_button)
	await _settle()
	_tap(_button(online,"提前结束对局"))
	check(_button(online,"结束对局")!=null,"host must confirm before ending")
	_tap(_button(online,"继续对局"))
	check(online.board==board and not online.has_node("PhoneDialog"),"cancelling keeps the original board")
	var room: Dictionary = online.data.room.duplicate(true)
	room.rev = 2
	room.game = {"stage":"draft","number":2,"seat":0,"ready":3,"cards":[Cards.Id.CHEF],
		"offers":[Cards.Id.LAST_DANCE,Cards.Id.WORTH_WAITING,Cards.Id.REFORGE]}
	board.update_room(room)
	await _settle()
	_controls_fit(online)
	await _capture("draft")
	var history := []
	for i in range(5):
		history.append({"delta":[54,-8,-38,-8],"winner":0,"result":"点胡 30 番","payment":"其余三家各付底分 8 分，放铳者另付 30 分。",
			"details":{"清一色":24,"门前清":2,"平和":2,"一般高":1,"无字":1}})
	room = room.duplicate(true)
	room.rev = 3
	room.game = {"stage":"score","number":4,"total_hands":5,"seat":0,"scores":[214,-125,-249,160],"history":history.slice(0,4),
		"cards":cards,"carry":range(18),"confirmed":false,"wildcard":33}
	board.update_room(room)
	await _settle()
	for i in range(5):
		_tap(_tiles(board)[i])
	await _settle()
	_controls_fit(online)
	check(board.selected.size()==5 and not _button(board,"带入五张").disabled,"eighteen physical tiles fit with five selected")
	var recap: ScrollContainer = board.controls.find_children("*","ScrollContainer",false,false)[0]
	for row in recap.get_child(0).get_children():
		check(row.size.x>800 and row.size.y>=30,"score history rows visible: %s at %s in %s" % [row.size,row.position,recap.size])
	await _capture("carry")
	room = room.duplicate(true)
	room.rev = 4
	room.game.stage = "finished"
	room.game.number = 5
	room.game.history = history
	board.update_room(room)
	await _settle()
	_controls_fit(online)
	await _capture("scores")

func _check_rule(item: Choice) -> void:
	var text := item.accessibility_description
	check(item.rule_text.replace("\u00a0"," ") == text.replace("\u00a0"," "),"preserve rule text for "+item.accessibility_name)
	var layout := TextParagraph.new()
	layout.width = Choice.RULE_BOUNDS.size.x
	layout.break_flags = Choice.Art.WRAP
	layout.add_string(item.rule_text,item.font,item.rule_size)
	check(layout.get_size().y<=Choice.RULE_BOUNDS.size.y,"rule fits for "+item.accessibility_name)
	if text.length()>20:
		check(layout.get_line_count()>1,"long rule wraps for "+item.accessibility_name)
	for i in range(1,layout.get_line_count()):
		var start := layout.get_line_range(i).x
		var last := text.left(start).strip_edges().right(1)
		var first := text.substr(start).strip_edges().left(1)
		check(not (last.is_valid_int() and first in "番张次点个"),"split quantity in "+item.accessibility_name)

func _table() -> void:
	for seat in [1,3]:
		var river := Layout.river_slot(seat,0,8).merge(Layout.river_slot(seat,7,8))
		for count in [13,14,15]:
			for index in range(count):
				var slot := Layout.back_slot(seat,index,count)
				check(not river.intersects(slot),"seat %d backs clear the river at %d tiles" % [seat,count])
		var kongs := [{"tiles":[0,0,0,0]},{"tiles":[1,1,1,1]}]
		var last := Layout.meld_slot(seat,kongs,1)
		var start := Layout.meld_slot(seat,kongs,0).position.x
		var end := last.position.x+4*(last.size.x+1)
		check(end<=river.position.x if seat==3 else start>=river.end.x,"two kongs clear the river")
	var table = Table.instantiate()
	table.store = table.Store.new(":memory:")
	root.add_child(table)
	table.set_process(false)
	table._process(3)
	table._process(3)
	var game: Round = table.game
	game.wildcard = 33
	game.hands[0] = [1,2,9,10,11,18,19,20,27,27,27,31,31,28]
	game.drawn = 28
	for seat in range(4):
		game.rivers[seat] = range(14)
	table._refresh()
	await _settle()
	_controls_fit(table)
	var tiles := _tiles(table)
	check(tiles.size()==14 and tiles[0].size.x>=88,"phone hand fills bottom row")
	_tap(tiles[8])
	_tap(tiles[9])
	check(tiles[9].armed and not tiles[8].armed and game.rivers[0].size()==14,"matching physical copies do not confirm one another")
	await _settle()
	await _capture("table")
	table._back()
	check(not tiles[9].armed and not table.has_node("PhoneDialog"),"back deselects")
	var phone: Phone = table.get_children().filter(func(node): return node is Phone)[0]
	var view: Rect2 = root.get_visible_rect()
	phone._place(view,view.grow_side(SIDE_LEFT,-65))
	var before: HandTile = _tiles(table)[2]
	before.pressed.emit()
	phone._place(view,view.grow_side(SIDE_RIGHT,-65))
	check(_tiles(table)[2]==before and before.armed,"flipping landscape preserves the physical selection")
	phone._place(view,view)
	await _settle()
	_tap(_button(table,"主菜单"))
	check(table.has_node("PhoneDialog"),"exit confirmation")
	_tap(_button(table,"继续对局"))
	_tap(_button(table,"玩法说明"))
	await _settle()
	_controls_fit(table)
	await _capture("rules")
	_tap(_button(table,"完整番表"))
	await _settle()
	check(table.book.matches.size()==81,"illustrated fan book covers 81 patterns")
	_controls_fit(table)
	await _capture("fans")
	table._back()
	check(table.rules_open and not table.fans_open,"back from fan list to instructions")
	table._back()
	await _settle()
	_tap(_button(table,"听牌"))
	await _settle()
	var picker = table.controls.get_child(-1)
	var target: HandTile = picker.buttons.back()
	_tap(target)
	check(target.armed and picker.preview.has(0) and not game.listening(0),"tap previews live waits")
	_controls_fit(table)
	await _capture("waits")
	_tap(target)
	check(game.listening(0) and game.rivers[0].back()==28,"second tap declares a legal wait")
	game.start_hand()
	table.motion.reset()
	game.hands = [[0,1,3,4,7,8,10,12,15,19,25,27,32],[],[],[2]]
	game.turn = 3
	game.phase = Round.Phase.DISCARD
	table._play_discard(2,Layout.back_slot(3,0,1))
	table._process(1)
	await _settle()
	var row: Control = table.controls.get_node("Actions")
	check(row.get_rect().end.y<=718 and row.size.y>=76,"claim buttons clear the hand")
	_controls_fit(table)
	await _capture("claims")
	_tap(_button(table,"吃 234"))
	check(game.melds[0].size()==1,"claim using the touch row")
	table._process(1)
	_tap(_tiles(table)[0])
	check(game.rivers[0].is_empty(),"first tap after claim does not discard")
	_tap(_tiles(table)[0])
	check(game.rivers[0].size()==1,"confirm after a claim")
	await _win(table)
	_tap(_button(table,"测试模式"))
	await _settle()
	var page_count := ceili(Cards.CARDS.size()/3.0)
	var inspected := {}
	for page in range(page_count):
		_controls_fit(table)
		var choices: Array = table.controls.get_child(0).get_children().filter(func(c): return c is Choice)
		check(choices.size()==mini(3,Cards.CARDS.size()-3*page),"test page %d" % page)
		for item in choices:
			inspected[item.card_id] = true
			_check_rule(item)
		if page==0 or page==page_count-1:
			await _capture("card-"+str(page))
		if page<page_count-1:
			_tap(_button(table,"下一页"))
	check(inspected.size()==Cards.CARDS.size(),"all augment descriptions available")
	var trial = table.controls.get_child(0)
	_tap(trial.search)
	trial.search.text = "100"
	trial.search.text_changed.emit(trial.search.text)
	check(trial.faces.size()==1 and trial.page==0 and trial.faces[0].card_id==Cards.Id.STAR_SWAP and trial.search.has_focus(),"trial jumps from last page to #100")
	_tap(_button(trial,"番型表"))
	await _settle()
	check(table.fans_open and not trial.search.has_focus(),"consult guide while picking a trial card")
	_tap(_button(table,"返回选卡"))
	check(not table.fans_open and trial.search.text=="100" and trial.faces[0].card_id==Cards.Id.STAR_SWAP,"keep trial search when closing guide")
	_tap(trial.tiers[0])
	check(trial.faces.is_empty() and trial.empty.visible and trial.previous.disabled and trial.next.disabled,"trial handles no results")
	_tap(trial.tiers[0])
	check(trial.faces.size()==1 and trial.tier==-1,"tap active tier to deselect")
	trial.search.clear()
	_tap(trial.tiers[2])
	check(trial.faces.size()==3 and trial.faces.all(func(c): return c.tier==Cards.Tier.PRISMATIC),"filter trial by tier")
	_controls_fit(table)
	await _settle()
	_tap(_button(table,"返回"))
	check(not table.choosing_augment,"close test selection")
	table._start_test(Cards.Id.REFORGE)
	table._process(3)
	_tap(_tiles(table)[0])
	check(table.tray.staged.size()==1 and _tiles(table).size()==12,"stage by tapping the hand")
	_tap_at(table.get_global_transform()*Layout.augment_slot(0,7).get_center())
	check(table.tray.staged.is_empty() and _tiles(table).size()==13,"return a staged tile")
	table.game.number = 0
	table._start_test(Cards.Id.GRAB_BAG)
	table._process(3)
	table._process(3)
	await _settle()
	_tap_at(table.get_global_transform()*Layout.augment_slot(0,5).get_center())
	check(table.tray.pool_slot==0,"arm a swap from the pool")
	await _capture("swap")
	var outgoing: int = _tiles(table)[0].tile
	var expected: Array = table.game.hands[0].duplicate()
	expected.erase(outgoing)
	expected.append(table.game.exchange_pool[0])
	expected.sort()
	_tap(_tiles(table)[0])
	check(table.tray.pool_slot<0 and table.game.exchange_pool.has(outgoing) and table.game.hands[0]==expected,"swap by tapping hand")
	table.game.number = 0
	table._start_test(Cards.Id.PANDORA)
	table._process(3)
	table._process(3)
	# The bench refreshes the action row synchronously. Always exercise a hand
	# that can declare ready instead of depending on the random opening deal.
	table.game.wildcard = 33
	table.game.hands[0] = [1,2,9,10,11,18,19,20,27,27,27,31,31,28]
	table.game.drawn = 28
	table._refresh()
	await _settle()
	_tap(_button(table,"＋"))
	_tap(_tiles(table)[0])
	check(table.game.bench[0]>=0 and _tiles(table).size()==13,"tap to reserve a tile")
	var ready := _button(table,"听牌")
	check(ready != null and ready.size.y >= 77,"ready button is touch-sized immediately after a bench change")
	_controls_fit(table)
	await _settle()
	_controls_fit(table)
	await _capture("bench")
	table.game.number = 0
	table._start_test(Cards.Id.STARGAZE)
	table._process(3)
	await _settle()
	var stars: Stargaze = table.controls.get_children().filter(func(c): return c is Stargaze)[0]
	_tap(stars.slots[0])
	_tap(stars.slots[2])
	check(stars.order[0]==2 and stars.order[2]==0,"reorder stargaze by touch")
	_controls_fit(table)
	await _capture("stars")
	table.free()
	await process_frame

func _win(table) -> void:
	var g: Round = table.game
	g.start_hand()
	table.motion.reset()
	g.wildcard = 33
	g.opening_draw = false
	g.flowers[0] = [34]
	g.hands = [[0,0,1,1,2,2,3,3,4,4,5,5,6,33],[],[],[]]
	g.turn = 0
	g.drawn = 33
	table._refresh()
	await _settle()
	_tap(_button(table,"自摸胡牌"))
	await _settle()
	_controls_fit(table)
	var picker = table.controls.get_child(0)
	picker._filter("不存在的和法")
	check(_button(table,"按此牌型胡牌").disabled,"no choice when search yields no results")
	picker._filter("清一色")
	await _settle()
	var second: Rect2 = picker.list.get_item_rect(1)
	_tap_at(picker.list.get_global_transform()*second.get_center())
	check(picker.selected==picker.visible_indices[1],"select filtered division")
	var chosen: Dictionary = table.win_options[picker.selected]
	await _capture("win")
	_tap(_button(table,"按此牌型胡牌"))
	await _settle()
	check(g.winner==0 and g.winning_score==chosen,"the selected wildcard division is scored")
	_tap(_button(table,"跳过动画"))
	await _settle()
	_controls_fit(table)
	await _capture("settlement")
	_tap(_button(table,"下一步"))
	await _settle()
	check(table.settlement.payment_visible,"view payments before the next deal")
	await _capture("payment")
	_tap(_button(table,"开始下一局"))
	check(table.settlement==null,"new deal clears settlement")

func _run() -> void:
	Phone.active = true
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	for dimensions in [Vector2i(960,720),Vector2i(1280,720),Vector2i(1440,720),Vector2i(1600,720),Vector2i(1680,720)]:
		root.size = dimensions
		await _settle()
		var view := Rect2(Vector2.ZERO,dimensions)
		for inset in [Rect2(77,0,dimensions.x-77,dimensions.y-22),Rect2(0,0,dimensions.x-93,dimensions.y)]:
			var transform := Phone.fit(view,inset)
			var fitted: Rect2 = transform*Rect2(Vector2.ZERO,Phone.BASE)
			check(inset.grow(1).encloses(fitted) and inset.get_center().is_equal_approx(fitted.get_center()),"asymmetric cutout")
		await _pages()
		await _table()
		print("Phone ",dimensions," → ",Phone.bounds())
		check(absf(Phone.bounds().size.x-maxf(1440,900.0*dimensions.x/dimensions.y))<2,"expanded width")
	print("Phone UI: ",failures," failures.")
	quit(1 if failures else 0)
