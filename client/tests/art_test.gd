extends "res://tests/character_ui_test.gd"

# Reuse the real per-viewer JSON fixtures. No writing to the user's choice file.
const Scenery = preload("res://ui/table_scenery.gd")
const Cue = preload("res://ui/character_cue.gd")
const Portrait = preload("res://ui/character_art.gd")
const Shorts = preload("res://ui/short_film.gd")
const Gallery = preload("res://ui/film_gallery.gd")
const Illustrations = preload("res://ui/augment_art.gd")
const Cinematic = preload("res://ui/fan_cinematic.gd")
const PREF := "user://art-check.cfg"
const Table = preload("res://table.tscn")
var rendered := DisplayServer.get_name()!="headless"

func _shot(tag: String) -> void:
	await process_frame
	if not rendered or not OS.get_cmdline_user_args().has("--captures"):
		return
	await RenderingServer.frame_post_draw
	var folder := ProjectSettings.globalize_path("res://../build/art-qa/")
	var suffix := "-%d"%root.size.x if Phone.active else ""
	DirAccess.make_dir_recursive_absolute(folder)
	check(root.get_texture().get_image().save_png(folder+tag+suffix+".png")==OK,"saved "+tag)

func _find(page_root: Node, caption: String) -> Button:
	for item in page_root.find_children("*","Button",true,false):
		if item.text==caption:
			return item
	return null

func _run() -> void:
	set_meta("title_shown",true)
	await _art_lifetime()
	_weather_budget()
	await _choose()
	await _standard()
	await _panels()
	_pose_layers()
	await _action()
	await _scores()
	_combined_fans()
	await _fourfold()
	for row in McrCalculator.catalog():
		check(Shorts.TITLES.has(row.name)==(int(row.value) in [64,48]),"48 and 64 only "+str(row.name))
		if Shorts.TITLES.has(row.name):
			check(Shorts.TITLES[row.name].value==int(row.value),"correct gallery tier "+str(row.name))
	for id in Portrait.Characters.ROSTER:
		check(Portrait.pose(id).get_size()==Vector2(640,640),"action art")
		check(Portrait.pose(id,true).get_size()==Vector2(640,800),"victory art")
	Scenery.restore()
	await process_frame
	finish("Table scenery, poses, score cards and 64/48-fan films")

func _sheets_in_memory() -> int:
	var count := 0
	for i in range(1,23):
		if ResourceLoader.has_cached("res://assets/ink/cards%d.webp"%i):
			count += 1
	return count

func _art_lifetime() -> void:
	check(_sheets_in_memory()==0,"menu scripts do not pin the catalog")
	for name in Cinematic.SHEETS:
		check(not ResourceLoader.has_cached("res://assets/settlement/%s.webp"%name),"lazy painting "+name)
	var menu = Menu.instantiate()
	menu.store = db
	root.add_child(menu)
	menu.catalog_button.pressed.emit()
	var catalog = menu.overlay
	for index in range(ceili(float(catalog.ids.size())/catalog.PER_PAGE)):
		if index:
			catalog._turn(1)
		await process_frame
		for card in catalog.entries.get_children():
			check(card.illustration!=null and card.illustration.get_width()>0,"visible thumbnail owns art")
		check(catalog.nearby.sheets.size()<=5,"bounded read-ahead")
		check(Illustrations._textures.size()<=Illustrations.RECENT_ICONS,"bounded icon cache")
	catalog._turn(-1)
	catalog._filter(1)
	await process_frame
	# Close even if the next sheet is still being read.
	menu._back()
	menu.free()
	await process_frame
	await process_frame
	check(_sheets_in_memory()<=Illustrations.RECENT_ICONS,"page references released on exit")
	var feature := Cinematic.new()
	root.add_child(feature)
	for title in ["大四喜","三杠","清一色","组合龙","七对"]:
		feature.play_at(title,24,0.4)
		var index: int = Cinematic.SCENES[title][0]/9
		var atlas := feature.paint.get_shader_parameter("paintings") as Texture2D
		check(atlas!=null and atlas.resource_path.ends_with(Cinematic.SHEETS[index]+".webp"),"fallback sheet "+title)
	feature.free()

func _weather_budget() -> void:
	var layer := Scenery.new()
	root.add_child(layer)
	layer.configure("rain",true)
	layer._process(1.5)
	for i in 10:
		layer._process(0.05)
	check(not layer.motion_paused,"ignore suspend gaps and brief dips")
	for i in 11:
		layer._process(0.05)
	check(layer.motion_paused==Phone.active and layer.allow_motion,"only pause mobile decoration")
	var before := layer.clock
	for i in 120:
		layer._process(1.0/60)
	check(not Phone.active or layer.clock==before,"avoid early recovery")
	for i in 70:
		layer._process(1.0/60)
	check(not layer.motion_paused and layer.clock>before,"recover without preference writes")
	layer.configure("dusk",false)
	check(not layer.is_processing(),"manual preference wins")
	layer.free()

func _choose() -> void:
	var bad := ConfigFile.new()
	bad.set_value("table","scene","not-installed")
	bad.set_value("table","motion",7)
	check(bad.save(PREF)==OK,"test preference")
	Scenery.restore(PREF)
	check(Scenery.selected=="lake" and Scenery.animated,"safe defaults for stale preferences")
	check(Scenery.save("unknown",false,PREF)==ERR_INVALID_PARAMETER,"reject unknown table")
	var menu = Menu.instantiate()
	menu.store = db
	root.add_child(menu)
	check(not menu.settings_button.get_rect().intersects(menu.catalog_button.get_rect()),"separate gear button")
	await _shot("home")
	menu.settings_button.pressed.emit()
	var settings = menu.overlay
	await _shot("settings")
	settings.scenery_button.pressed.emit()
	var picker = settings.picker
	picker.path = PREF
	check(picker.options.size()==3 and picker.confirm.disabled,"three scenes, current marked")
	picker.options.rain.pressed.emit()
	check(picker.weather.is_processing() and Scenery.selected=="lake","preview without saving")
	await _shot("picker")
	picker.toggle.pressed.emit()
	check(not picker.weather.is_processing(),"static mode stops the weather clock")
	picker.confirm.pressed.emit()
	await process_frame
	Scenery.restore(PREF)
	check(Scenery.selected=="rain" and not Scenery.animated,"remember both choices")
	check(menu.overlay==settings and settings.panel.visible and settings.scenery_button.text=="雨打竹窗","save returns to updated settings")
	settings.scenery_button.pressed.emit()
	settings.picker.options.dusk.pressed.emit()
	menu._back()
	check(Scenery.selected=="rain" and settings.picker==null and settings.panel.visible,"cancel preview returns to settings")
	menu._back()
	await process_frame
	menu.character_button.pressed.emit()
	await _shot("roster")
	menu._back()
	await process_frame
	menu._gallery()
	var films: Gallery = menu.overlay
	films.tabs[1].button_pressed = true
	films.tabs[1].pressed.emit()
	check(films.short_group and films.cards.size()==6,"new gallery group")
	for tile in films.cards:
		check(Phone.bounds().encloses(Rect2(tile.position,tile.size*tile.scale)),"cover fits")
	for i in 13:
		await process_frame
	await _shot("films")
	films.tabs[2].pressed.emit()
	check(films.titles==["一色四同顺","一色四节高"],"both 48-fan covers")
	for i in films.tabs.size():
		check(Phone.bounds().encloses(films.tabs[i].get_rect()),"group button fits")
		if i:
			check(not films.tabs[i-1].get_rect().intersects(films.tabs[i].get_rect()),"separate group buttons")
	for tile in films.cards:
		check(Phone.bounds().encloses(Rect2(tile.position,tile.size*tile.scale)),"48-fan cover fits")
	if rendered and OS.get_cmdline_user_args().has("--captures"):
		for i in 120:
			if films.player.stream_position>=1.65 or films.ended: break
			await process_frame
	await _shot("films-48")
	menu._back()
	menu.free()
	await process_frame

func _standard() -> void:
	for id in ["lake","rain","dusk"]:
		check(Scenery.save(id,true,PREF)==OK,"apply "+id)
		var table = Table.instantiate()
		table.store = Store.new(":memory:")
		root.add_child(table)
		table.set_process(false)
		var g: Round = table.game
		g.rng.seed = 219
		g.number = 0
		table._new_hand()
		for i in 56:
			check(g.discard(g.drawn),"fixed midgame discard")
			g.resolve({})
		table.motion.reset()
		table._refresh()
		var layer: Scenery = table.felt.weather
		check(layer.theme_id==id and layer.is_processing()==(id!="lake"),"active weather "+id)
		check(layer.get_parent().show_behind_parent,"weather below tile faces")
		await _shot(id)
		table.free()
		await process_frame

func _host() -> Control:
	var host := Control.new()
	root.add_child(host)
	host.size = Phone.BASE
	Phone.mount(host,func():pass,func():pass)
	return host

func _panels() -> void:
	Scenery.save("rain",true,PREF)
	var table = Table.instantiate()
	table.store = Store.new(":memory:")
	root.add_child(table)
	table.set_process(false)
	var layer: Scenery = table.felt.weather
	table._start_test(Cards.Id.PANDORA)
	check(layer.left_clear!=Phone.active and layer.right_clear,"local bench covers only the left eave on phones")
	table._start_test(Cards.Id.CHEF)
	check(layer.left_clear and layer.right_clear!=Phone.active,"local item bar covers only the right eave on phones")
	table._leave_tests()
	check(layer.left_clear and layer.right_clear and layer.is_processing(),"ordinary table restores both edges")
	table.free()
	var state := _fixture(3)
	state.game.augment_pools[0] = [Cards.Id.PANDORA,Cards.Id.CHEF]
	var host := _host()
	var board := Board.new()
	board.room = _room(state,1)
	host.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.set_process(false)
	layer = board.felt.weather
	check(layer.is_processing()!=Phone.active and board.item_bar!=null,"both edges occupied stop the mobile effect clock")
	await _shot("panels")
	state.game.augment_pools[0] = [Cards.Id.PANDORA]
	board.update_room(_room(state,2))
	check(layer.is_processing() and layer.left_clear!=Phone.active and layer.right_clear,"item bar removed in new snapshot")
	state.game.augment_pools[0] = [Cards.Id.CHEF]
	board.update_room(_room(state,3))
	check(layer.left_clear and layer.right_clear!=Phone.active,"bench removed in new snapshot")
	host.free()
	await process_frame

func _pose_layers() -> void:
	for id in Portrait.Characters.ROSTER:
		var key: String = Portrait.Characters.ROSTER[id].portrait
		var rig := Cue.Motion._rig(key)
		var first := Cue.Motion.joints(key,.22)
		var later := Cue.Motion.joints(key,.62)
		check(rig.body.get_surface_count()==1 and rig.layers.size()>=3,"complete cutout "+key)
		for part in rig.layers:
			var transform: Transform2D = first[part]
			check(is_equal_approx(transform.determinant(),1.0),"rigid joint "+key+" "+part)
			check(not transform.is_equal_approx(later[part]),"moving layer "+key+" "+part)
			check(rig.layers[part].get_surface_count()==1,"triangulated layer "+key+" "+part)
		check(first==Cue.Motion.joints(key,.22),"replaying the same moment keeps the pose "+key)
	var strike := Cue.Motion.joints("drummer",.25)
	check((strike.arm*Vector2(242,509)).is_equal_approx(strike.mallet*Vector2(242,509)),"hand holds the mallet")
	check((strike.mallet*Vector2(435,590)).is_equal_approx(strike.fringe*Vector2(435,590)),"tassel follows the mallet")
	var bell := Cue.Motion.joints("chime",.24)
	check((bell.bell*Vector2(190,351)).is_equal_approx(bell.clapper*Vector2(190,351)),"bell and clapper stay joined")
	check((bell.clapper*Vector2(197,405)).is_equal_approx(bell.paper*Vector2(197,405)),"paper follows the cord")
	var pull := Cue.Motion.joints("umbrella",.27)
	check((pull.canopy*Vector2(449,365)).is_equal_approx(pull.pendant*Vector2(449,365)),"umbrella knot stays attached")

func _action() -> void:
	Scenery.save("rain",true,PREF)
	var host := _host()
	var board := Board.new()
	var state := _fixture(3)
	board.room = _room(state,1)
	host.add_child(board)
	board.set_process(false)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var hand: Array = state.game.hands[0]
	check(state.move(0,{"op":"technique","value":31,"extra":-1,"tiles":[29]}),"guard discard")
	for event in state.events[0]:
		event.rev = 2
	board.update_room(_room(state,2))
	check(hand.size()==13 and board.motion.queue.size()>=2,"one discard before the guard")
	board._process(2.0)
	if board.motion.kind()==board.motion.Kind.TECHNIQUE:
		board._process(0.3)
		var event: Dictionary = board.motion.queue.front()
		var cue := Cue.picture_rect(event)
		check(event.hero==3 and PackedInt32Array(event.faces)==PackedInt32Array([31]) and cue.size.x>=172,
			"full umbrella pose with public face %s %s %s"%[event.hero,event.faces,cue])
		board.update_room(board.room.duplicate(true))
		check(is_equal_approx(board.motion.elapsed,0.3),"duplicate snapshot keeps progress")
		await _shot("action")
		var crowded := event.duplicate(true)
		crowded.view.rivers[2] = range(30)
		var top := Board.Layout.river_slot(2,29,30)
		check(Cue.picture_rect(crowded).position.y>top.end.y+4,"pose stays below a full river")
		for side in [1,3]:
			for index in 24:
				check(not Board.Layout.river_slot(side,index,24).intersects(Cue.PANEL),"side discard visible")
		board._process(2.0)
	else:
		check(false,"guard action queued")
	var joined := Board.new()
	joined.room = board.room.duplicate(true)
	host.add_child(joined)
	var faces: Array = joined.controls.get_node("Skill0").state.faces
	check(joined.motion.actions_ready() and PackedInt32Array(faces)==PackedInt32Array([31]),
		"reconnect restores the mark without replaying the cue %s"%str(faces))
	host.free()
	await process_frame

func _scores() -> void:
	var host := _host()
	var state := _fixture(3)
	var g := state.game
	g.drawn = 30
	g.flowers[0] = []
	g.hands[0] = [0,0,0,3,3,3,10,10,10,25,25,25,30,30]
	check(state.move(0,{"op":"win"}),"four concealed pungs")
	state.advance()
	var board := Board.new()
	board.room = _room(state,1)
	host.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.set_process(false)
	var result := board.settlement
	if result==null:
		check(false,"score presentation")
		host.free()
		return
	var index := result.names.find("四暗刻")
	var displayed := []
	for group in result._hand_groups():
		displayed.append_array(Array(PackedInt32Array(group)))
	check(displayed.size()==13 and displayed.count(30)==1,"one winning North drawn separately from "+str(displayed))
	var score := result.game.winning_score.duplicate(true)
	result.game.winning_score.groups = JSON.parse_string("[[0,0,0],[3,3,3],[10,10,10],[25,25,25],[30,30]]")
	result.game.winning_score.win_as = 30.0
	result.game.hands[0][0] = result.game.wildcard
	var groups := result._hand_groups()
	check(groups[0]==[0,0,result.game.wildcard] and groups[4]==[30],"numeric JSON groups keep a physical wildcard and one North")
	result.game.hands[0][0] = 0
	result.game.winning_score = score
	check(index>=0 and result.has_feature("四暗刻") and not result.has_feature("碰碰和"),"counted fan only")
	result.advance(result.fan_starts[index]+0.01)
	var feature := result.feature
	if rendered:
		for i in 22:
			await process_frame
			result.advance(board.get_process_delta_time())
		check(feature.player!=null and feature.player.is_playing() and not feature.painting.visible,"live Theora playback")
	var before := result.elapsed
	board._open_fans()
	board._process(0.5)
	check(result.elapsed==before and not result.visible,"guide suspends the settlement timeline")
	if rendered:
		check(feature.player.paused,"pause under the guide")
	check(board.cancel_action() and result.visible,"close the guide to resume")
	if rendered:
		check(not feature.player.paused,"resume the same film")
		await _shot("settlement")
	else:
		check(feature.painting.visible and feature.player==null,"artwork remains usable without video")
	result.finish()
	check(not feature.visible and (not feature.player or not feature.player.stream),"skip releases the video")
	_find(result,"下一步").pressed.emit()
	var card = board.controls.get_node("Score0")
	check(card.winner and card.hero==3 and card.change==g.scores[0],"winner and real net score")
	check(_find(board,"继续下一局")!=null,"no extra confirmation")
	await _shot("winner")
	# Keep a single history and move the last win round the table. A draw
	# must clear the winner. Seat zero wins overall despite losing hand five.
	for i in range(1,5):
		var value := board.room.duplicate(true)
		value.rev = 2+i
		value.game.input_rev = value.rev
		var owner: int = [0,1,2,-1,3][i]
		var row: Dictionary = value.game.history.front().duplicate(true)
		row.winner = owner
		row.delta = [0,0,0,0] if owner<0 else [-33,-33,-33,-33]
		if owner>=0:
			row.delta[owner] = 99
			row.details = {"七对":24,"自摸":1}
			row.result = "自摸 · 25 番"
			row.payment = "三家各付 33 分，赢家共得 99 分"
		else:
			row.result = "流局"
			row.details.clear()
			row.payment = "流局"
		for seat in 4:
			value.game.scores[seat] += row.delta[seat]
		value.game.history.append(row)
		value.game.number = i+1
		board.settled_round = i+1
		value.game.stage = "finished" if i==4 else "between"
		value.game.carry = range(18) if i==1 else []
		board.update_room(value)
		for seat in 4:
			var panel = board.controls.get_node("Score%d"%seat)
			check(panel.winner==(seat==owner),"mark exactly the last winner, none after a draw")
			check(panel.hero==value.game.characters[seat] and panel.total==value.game.scores[seat] and panel.change==row.delta[seat],"per-seat score and pose")
			check(Phone.bounds().encloses(panel.get_rect()),"score inside safe area")
		if i==1:
			check(_find(board,"跳过留牌")!=null,"retain option to skip carry")
			await _shot("carry")
		if i==2:
			await _shot("weaver")
		if i==4:
			check(board.controls.get_node("Score0").leader and not board.controls.get_node("Score3").leader,"total leader distinct from final winner")
			check(_find(board,"返回大厅")!=null,"total retains the leave action")
			await _shot("total")
			var history: ScrollContainer = board.controls.find_children("*","ScrollContainer",false,false).front()
			check(history.get_child(0).size.y<=history.size.y,"all five results and short payment fit at once")
	host.free()
	await process_frame

func _combined_fans() -> void:
	var state := _fixture(3)
	var g := state.game
	g.drawn = 31
	g.flowers[0] = []
	g.hands[0] = [27,27,27,28,28,28,29,29,29,30,30,30,31,31]
	check(state.move(0,{"op":"win"}),"four winds win")
	state.advance()
	var board := Board.new()
	board.room = _room(state,1)
	root.add_child(board)
	var result := board.settlement
	check(result.opening_fans.has("大四喜") and not result.has_feature("大四喜"),"88 fan plays once in the opening")
	check(result.intro.groups.front().size()==13,"winning tile is separate in the opening too")
	var seen := []
	for i in result.names.size():
		var title: String = result.names[i]
		if not Shorts.TITLES.has(title):
			continue
		result.advance(result.fan_starts[i]+0.01-result.elapsed)
		check(result.feature.visible and result.feature.key==title and not result.intro.visible,"own slot for "+title)
		if rendered:
			check(result.feature.player.stream==Shorts.stream(title),"matching film for "+title)
		seen.append(title)
		result.advance(Shorts.TIME)
		check(not result.feature.visible and result.pop.visible,"return to fan card")
	check(seen.size()==2 and seen.has("字一色") and seen.has("四暗刻"),"both scored 64s after one 88")
	result.finish()
	board.free()

func _fourfold() -> void:
	var hands := {
		"一色四同顺":[9,9,9,9,10,10,10,10,11,11,11,11,12,12],
		"一色四节高":[0,0,0,1,1,1,2,2,2,3,3,3,31,31],
	}
	for title in hands:
		var host := _host()
		var state := _fixture(3)
		var g := state.game
		g.flowers[0] = []
		g.hands[0] = hands[title].duplicate()
		g.drawn = g.hands[0].back()
		check(state.move(0,{"op":"win"}),"valid hand "+title)
		state.advance()
		var board := Board.new()
		board.room = _room(state,1)
		host.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.set_process(false)
		var result := board.settlement
		var index := result.names.find(title)
		check(index>=0 and result.has_feature(title) and result.amounts[title]==48,"scored 48 "+title)
		if index>=0:
			for other in hands:
				if other!=title:
					check(not result.has_feature(other),"total alone cannot trigger "+other)
			result.advance(result.fan_starts[index]+.01)
			var feature := result.feature
			check(feature.visible and feature.key==title and feature.amount==48,"own settlement slot "+title)
			if rendered:
				check(feature.player!=null and feature.player.stream==Shorts.stream(title),"matching film "+title)
				for i in 120:
					await process_frame
					result.advance(board.get_process_delta_time())
					if feature.progress>=.72: break
				check(feature.modulate.a>.95 and feature.player.stream_position>0 and feature.player.visible,
					"decoded picture visible during "+title)
				await _shot("score-"+Shorts.TITLES[title].file)
			else:
				check(feature.painting.visible and feature.player==null,"keep the fallback painting "+title)
			result.advance(result.fan_starts[index]+Shorts.TIME+.01-result.elapsed)
			check(not feature.visible and result.pop.visible,"same slot length "+title)
			check(feature.player==null or feature.player.stream==null,"release video "+title)
		result.finish()
		host.free()
		await process_frame
