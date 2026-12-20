extends "res://tests/fixtures/augment_cases.gd"

const Menu = preload("res://menu.tscn")
const Room = preload("res://local_room.tscn")
const Store = preload("res://game/local_store.gd")
const Hex = preload("res://game/local_hex.gd")
const Board = preload("res://ui/online_board.gd")
const Phone = preload("res://ui/phone.gd")
const WAIT := [0,1,2,6,7,8,12,14,19,20,21,27,27,29]
var page
var db := Store.new(":memory:")
var sent := []

class Lobby extends "res://ui/online.gd":
	var transmitted := []

	func _restore_login() -> void:
		pass

	func request(route: String, payload := {}) -> void:
		transmitted.append([route,payload])

func _initialize() -> void:
	call_deferred("_run")

func _capture(label: String) -> void:
	await process_frame
	if DisplayServer.get_name()=="headless" or not OS.get_cmdline_user_args().has("--captures"): return
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://../build/character-qa/")
	DirAccess.make_dir_recursive_absolute(dir)
	var suffix := "-phone" if Phone.active else ""
	check(root.get_texture().get_image().save_png(dir+label+suffix+".png")==OK,"save "+label)

func _join() -> void:
	var until := Time.get_ticks_msec()+15000
	while page.worker!=null and Time.get_ticks_msec()<until:
		await process_frame
	check(page.worker==null and not page.has_node("PhoneDialog"),"worker accepted selection")

func _run() -> void:
	set_meta("title_shown",true)
	var menu = Menu.instantiate()
	menu.store = db
	root.add_child(menu)
	await _capture("menu-profile")
	check(menu.character==Round.Characters.FIRST_PICK and menu.balance.text.contains("player"),"default portrait next to the player")
	check(not menu.character_button.get_rect().intersects(menu.history_button.get_rect()),"separate history and character controls")
	menu.character_button.pressed.emit()
	check(menu.overlay.cards.size()==5 and menu.overlay.confirm.disabled,"five portraits with the current character marked")
	menu.overlay.cards[1].pressed.emit()
	check(menu.voice.player.stream.resource_path.ends_with("QL01.mp3"),"portrait plays the character preview")
	await _capture("voice-preview")
	menu.overlay.cards[1].pressed.emit()
	check(menu.voice.player.stream.resource_path.ends_with("QL01.mp3"),"tap again replays the same preview")
	menu._back()
	await process_frame
	check(not menu.voice.player.playing,"cancel stops the preview")
	check(menu.overlay==null and db.preferred_character()==menu.character and db.progress().is_empty(),"back discards the preview")
	menu.character_button.pressed.emit()
	menu.overlay.cards[3].pressed.emit()
	check(menu.voice.player.stream.resource_path.ends_with("TY01.mp3"),"umbrella maker preview")
	menu.overlay.cards[2].pressed.emit()
	check(menu.voice.player.stream.resource_path.ends_with("XM01.mp3"),"drummer preview")
	menu.overlay.cards[5].pressed.emit()
	check(menu.voice.player.stream.resource_path.ends_with("AM01.mp3"),"Japanese preview")
	await _capture("chime")
	menu.overlay.cards[4].pressed.emit()
	check(menu.voice.player.stream.resource_path.ends_with("YS01.mp3"),"storyteller preview")
	await _capture("gallery")
	menu.overlay.confirm.pressed.emit()
	await _capture("menu-selected")
	check(menu.overlay==null and menu.character==4 and db.preferred_character()==4,"confirm updates the profile")
	check(menu.voice.player.stream.resource_path.ends_with("YS02.mp3"),"storyteller confirmation")
	menu.character_button.pressed.emit()
	menu.overlay.cards[1].pressed.emit()
	menu.overlay.confirm.pressed.emit()
	check(menu.overlay==null and menu.voice.player.stream.resource_path.ends_with("QL02.mp3"),"confirmation survives closing the picker")
	db.set_preferred_character(4)
	menu.settings_button.pressed.emit()
	var toggle: Button = menu.overlay.switches[Store.SKILLS]
	check(not toggle.button_pressed,"skills off by default")
	toggle.button_pressed = true
	check(db.enabled(Store.SKILLS),"enable the selected role from settings")
	await _capture("settings")
	menu._back()
	menu.free()
	page = Room.instantiate()
	page.store = db
	root.add_child(page)
	var role: Label = page.panel.get_node("LocalCharacterName")
	check(role.visible and role.text=="白砚生" and not page.panel.has_node("CharacterSwitch"),"room previews the saved choice")
	await _capture("lobby")
	page._enter()
	await _join()
	var board: Board = page.board
	check(board.gallery==null and board.g.stage=="draft" and board.g.characters[0]==4 and board.g.ready==3,"direct local draft with the selected role")
	await _capture("draft")
	var roster: Array = board.g.characters.duplicate()
	check(db.set_preferred_character(1) and db.set_enabled(Store.SKILLS,false) and db.set_enabled(Store.VOICES,false),"change preferences before resuming")
	page._reload()
	check(page.panel.get_node("LocalCharacterName").text=="白砚生" and not page.panel.has_node("CharacterSwitch"),"resume shows the original character")
	page._enter()
	await _join()
	board = page.board
	check(board.g.characters==roster and board.draft_panel.characters==roster,"matched draft on resume")
	check(board.draft_panel.players[1]=="人机 1·一般","draft includes bot levels")
	board.play.emit({"op":"pick","value":board.g.offers[0]})
	await _join()
	board._process(0.05)
	check(board.room.game.characters==roster and not board.voice.player,"saved roles stay active but pick and deal respect mute")
	page.free()
	await process_frame
	await _lobby()
	_online_pick()
	await _board()
	await _test_pack()
	# The dummy mixer releases stopped MP3 playbacks on its next audio ticks.
	await create_timer(0.25).timeout
	finish("Character room, tablet and desktop UI")

func _online_pick() -> void:
	var state := MatchState.new()
	state.start(Hex.NAMES,true)
	var board := Board.new()
	board.room = _room(state,1)
	board.play.connect(func(cmd): sent.append(cmd))
	root.add_child(board)
	check(board.gallery.current==0 and not board.gallery.confirm.disabled and board.gallery.cards.has(5),"new referee offers all five characters")
	board.gallery.cards[1].pressed.emit()
	board.update_room(board.room.duplicate(true))
	check(board.gallery.selected==1 and not board.gallery.pending,"same poll retains preview")
	board.gallery.confirm.pressed.emit()
	check(board.voice.player.stream.resource_path.ends_with("QL01.mp3"),"submission alone does not announce a choice")
	var action: Dictionary = sent.pop_back()
	check(board.gallery.pending and action.op=="character" and action.value==1 and state.move(0,action),"submit online pick")
	board.update_room(_room(state,2))
	check(board.voice.player.stream.resource_path.ends_with("QL02.mp3"),"server confirmation introduces the character")
	check(board.gallery.locked==1 and board.gallery.confirm.disabled,"server locks the online choice")
	board.free()
	board = Board.new()
	board.room = _room(state,3)
	board.room.game.erase("character_ids")
	root.add_child(board)
	check(board.gallery.cards.size()==4 and not board.gallery.cards.has(5),"legacy referee only offers supported IDs")
	board.free()

func _lobby() -> void:
	var online := Lobby.new()
	root.add_child(online)
	online.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var room := _room(_fixture(1),5)
	room.erase("game")
	room.status = "waiting"
	room.host_seat = 0
	online.data = {"user":{"name":"房主","points":0},"room":room,"friends":[],"challenges":[]}
	online.render()
	check(not online.page.find_child("CharacterSwitch",true,false),"legacy server has no unsupported option")
	check(not online.page.find_child("BotDifficulty",true,false),"legacy server does not promise hard bots")
	online.data.character_api = 1
	online.render()
	var toggle: Button = online.page.find_child("CharacterSwitch",true,false)
	toggle.button_pressed = true
	online.render()
	await _capture("online")
	toggle = online.page.find_child("CharacterSwitch",true,false)
	check(toggle.button_pressed,"poll preserves host preference")
	for b in online.page.find_children("*","Button",true,false):
		if b.text=="开始五局对战": b.pressed.emit()
	check(online.transmitted.back()==["start",{"code":room.code,"rev":5,"characters":true}],"character mode sent to server")
	online.data.bot_level_api = 1
	online.render()
	var difficulty: Button = online.page.find_child("BotDifficulty",true,false)
	difficulty.pressed.emit()
	for b in online.get_node("PhoneDialog").find_children("*","Button",true,false):
		if b.text=="困难": b.pressed.emit()
	online.render()
	await _capture("difficulty")
	check(online.page.find_child("BotDifficulty",true,false).text.ends_with("困难"),"poll preserves host's bot difficulty")
	for b in online.page.find_children("*","Button",true,false):
		if b.text=="开始五局对战": b.pressed.emit()
	check(online.transmitted.back()==["start",{"code":room.code,"rev":5,"characters":true,"bot_level":1}],"explicit difficulty sent with start")
	room.seat = 1
	online.render()
	check(not online.page.find_child("CharacterSwitch",true,false),"guest does not configure the match")
	check(not online.page.find_child("BotDifficulty",true,false),"only the host selects difficulty")
	online.free()

func _room(state: MatchState, rev: int) -> Dictionary:
	var view := state.view(0)
	view.input_rev = rev
	var members := []
	for name in Hex.NAMES:
		members.append({"name":name,"is_bot":members.size()>0,"points":0,"seat":members.size()})
	return JSON.parse_string(JSON.stringify({"code":"548325","seat":0,"members":members,"game":view,"rev":rev,"status":"playing"}))

func _fixture(id: int) -> MatchState:
	var state := MatchState.new()
	var g := state.game
	g.multiplayer_names = Hex.NAMES
	g.characters = [1,2,3,4]
	if id<=4: g.characters[id-1] = 1
	g.characters[0] = id
	g.rng.seed = 146
	g.start_hand()
	g.wildcard = 33
	g.opening_draw = false
	g.hands[0] = WAIT.duplicate() if id==4 else [0,1,2,3,4,5,11,12,21,23,26,29,31,31]
	g.drawn = 29
	g.rivers = [[4],[13],[3,6,1,18,24,31],[22,32,27,9,2]]
	g.augment_pools = [[Cards.Id.GLUTTON],[Cards.Id.COPY],[Cards.Id.RECONSIDER],[Cards.Id.HEROIC]]
	for seat in range(1,4):
		var kind: String = g.technique_for(seat).kind
		match kind:
			"show_chow": g.powers[seat].technique={"kind":kind,"faces":[11,12],"at":2}
			"guard_face": g.powers[seat].technique={"kind":kind,"faces":[13],"at":0}
			"predict_wait":
				g.powers[seat].technique={"kind":kind,"faces":[13,16],"truth":13}
				g.powers[seat].listening = true
	state.stage = "play"
	state.events = [[],[],[],[]]
	return state

func _board() -> void:
	var board := Board.new()
	var host := Control.new()
	root.add_child(host)
	host.size = Phone.BASE
	Phone.mount(host,func():pass,func():pass)
	var initial := _fixture(1)
	initial.game.bot_levels = [1,0,1,0]
	board.room = _room(initial,1)
	board.play.connect(func(cmd):sent.append(cmd))
	host.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _capture("table")
	check(board._seat_title(1).contains("人机 1·一般") and board._seat_title(2).contains("人机 2·困难"),"read per-seat levels from JSON")
	check(board._nickname(0)=="player" and board.room.members[2].name=="人机 2","preserve player and server identities")
	check(board._player_title(2).ends_with("·困难") and board.badges[1].accessibility_name.contains("·一般"),"levels on score cards and badges")
	board.room.members[1].name = "春风又绿江南岸明月何时照我还"
	var long_name := board._player_title(1)
	check(long_name.begins_with("唐小满 · 春") and long_name.ends_with("…") and board.font.get_string_size(long_name,HORIZONTAL_ALIGNMENT_LEFT,-1,28).x<=264,"long character and player title fits the smallest score card")
	board.room.members[1].name = Hex.NAMES[1]
	board.motion.hovered_face = 4
	check(board.hint().contains("五条"),"river preview uses numeric JSON faces")
	board.motion.hovered_face = -1
	var crowded := _fixture(1)
	crowded.game.augment_pools[0] = [Cards.Id.PANDORA,Cards.Id.OPEN_HAND]
	crowded.game.hands[2].append_array([3,4])
	board.update_room(_room(crowded,2))
	await _capture("revealed")
	var top: Rect2 = board.controls.get_node("Skill2").get_rect()
	for i in 15:
		var slot := Board.Layout.revealed_slot(2,i,15)
		check(not slot.intersects(top) and not slot.intersects(board.badges[2].get_rect()),"exposed top hand stays readable")
	for i in 2:
		check(not top.intersects(Board.Layout.bench_slot(i)),"reserve and portrait have independent hit areas")
	check(not top.intersects(Board.Layout.river_slot(2,0,12)),"do not cover river")
	board.controls.get_node("Skill3").pressed.emit()
	var other = board.controls.get_node("TechniquePicker")
	check(other.groups.is_empty() and not other.status.has("truth"),"opponent can inspect rules, never a private prompt")
	await _capture("inspect")
	check(board.cancel_action() and sent.is_empty(),"cancel info")
	var rev := 0
	for id in [1,2,3,5,4]:
		var state := _fixture(id)
		rev += 3
		board.update_room(_room(state,rev))
		var badge = board.controls.get_node("Skill0")
		check(badge.can_play,"skill ready "+str(id))
		badge.pressed.emit()
		var panel = board.controls.get_node("TechniquePicker")
		check(panel.confirm.disabled,"must select first")
		var index: int = 10 if id in [1,5] else state.game.hands[0].find(29)
		panel.choices.get_node("Hand%d"%index).pressed.emit()
		var picks: Array = [[22],[12,11],[31],[13,16],[2]][id-1]
		for face in picks:
			panel.choices.get_node(("Seat%d" if id==5 else "Face%d")%face).pressed.emit()
		check(not panel.confirm.disabled,"complete choice")
		board.update_room(board.room.duplicate(true))
		check(board.controls.get_node("TechniquePicker")==panel,"repeat poll retains choice")
		await _capture("skill%d"%id)
		check(board.cancel_action() and sent.is_empty(),"cancel before using")
		badge.pressed.emit()
		panel = board.controls.get_node("TechniquePicker")
		panel.choices.get_node("Hand%d"%index).pressed.emit()
		for face in picks:
			panel.choices.get_node(("Seat%d" if id==5 else "Face%d")%face).pressed.emit()
		panel.confirm.pressed.emit()
		var cmd: Dictionary = sent.pop_back()
		check(cmd.op=="technique" and state.move(0,JSON.parse_string(JSON.stringify(cmd))),"server accepts choice")
		for event in state.events[0]: event.rev=rev+1
		board.update_room(_room(state,rev+1))
		check(board.motion.queue.back().kind==board.motion.Kind.TECHNIQUE,"queued with ordinary animation")
		while not board.motion.actions_ready():
			if board.motion.kind()==board.motion.Kind.DISCARD:
				board.voice.stop()
				board._process(0.1)
				check(not board.voice.player.playing,"no report or ordinary listen ahead of skill "+str(id))
			if board.motion.kind()==board.motion.Kind.TECHNIQUE:
				check(board.motion.queue.front().skill==state.game.technique_for(0).kind,"motion uses the public ability")
				board._process(0.3)
				var take: String = ["QL16","XM15","TY15","YS15","AM15"][id-1]
				check(board.voice.player.stream.resource_path.ends_with(take+".mp3"),"skill plays on its visible step "+take)
				await _capture("replay" if id==1 else "replay%d"%id)
			board._process(5.0)
		check(board.g.techniques[0].used and not board.controls.get_node("Skill0").can_play,"spent after playback")
		if id==5:
			check(board.controls.get_node("Skill2").incoming==PackedStringArray(["自己 条"]),"public suit and owner on target portrait")
			await _capture("chime_target")
		if id==4:
			await _capture("listening")
			state.events = [[],[],[],[]]
			state.game.wall = [8,9,10,13]
			state.game._draw(0)
			check(state.move(0,{"op":"win"}),"commit predicted self-draw")
			state.advance()
			for event in state.events[0]: event.rev=rev+2
			board.update_room(_room(state,rev+2))
			check(board.motion.queue.back().kind==board.motion.Kind.TECHNIQUE and board.settlement==null,"prediction is revealed before settlement")
			while not board.motion.actions_ready():
				if board.motion.kind()==board.motion.Kind.TECHNIQUE:
					board._process(0.3)
					await _capture("seal")
				board._process(5.0)
			check(board.settlement!=null and board.settlement.game.winning_score.details.get("揭底")==8,"settlement includes the predicted tile")
			check(board.voice.player.stream.resource_path.ends_with("YS17.mp3"),"correct prediction replaces the ordinary self-draw line")
			check(board.settlement.seat_titles[0].contains("白砚生") and board.settlement.seat_titles[0].contains(Hex.NAMES[0]),"match winner keeps both their character and player name")
			board.settlement.finish()
			await _capture("settlement")
	host.free()

func _test_pack() -> void:
	var table = preload("res://table.tscn").instantiate()
	table.store = db
	root.add_child(table)
	var id := add_pack_card("announce",[{"on":"before_discard","action":"technique","kind":"predict_wait","name":"出题","value":5}])
	table._start_test(id)
	var g: Round = table.game
	g.hands[0] = WAIT.duplicate()
	g.turn = 0
	g.phase = Round.Phase.DISCARD
	g.wildcard = 33
	g.drawn = 29
	table.motion.reset()
	table._refresh()
	table._skill()
	var picker = table.controls.get_node("TechniquePicker")
	picker.choices.get_node("Hand13").pressed.emit()
	picker.choices.get_node("Face13").pressed.emit()
	picker.choices.get_node("Face16").pressed.emit()
	picker.confirm.pressed.emit()
	check(g.listening(0) and g.Technique.bonus(g,0,13)==5,"mod card uses shared skill controls")
	check(table.motion.queue.map(func(event):return event.kind)==[Board.Motion.Kind.DISCARD,Board.Motion.Kind.TECHNIQUE],"trial discard before activation")
	table.free()
