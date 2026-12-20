extends Node

# Only the standalone benchmark APK includes this entry point. Load the real scenes
# on demand so the harness itself does not pin menu, table or gallery resources.
var phase := ""
var last_us := 0
var intervals := PackedInt64Array()
var failures := 0
var texture_peak := 0
var running := false

func _ready() -> void:
	RenderingServer.frame_post_draw.connect(_frame)
	call_deferred("_run")

func _notification(what: int) -> void:
	if running and what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_check(false,"application left foreground")

func _log(kind: String, data: Dictionary) -> void:
	data["event"] = kind
	print("ZJPERF " + JSON.stringify(data))

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		_log("failure", {"message":message})

func _frame() -> void:
	if not phase.is_empty():
		var now := Time.get_ticks_usec()
		intervals.append(now - last_us)
		last_us = now
		texture_peak = maxi(texture_peak,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED))

func _begin(label: String) -> void:
	_log("start", {"name":label})
	intervals.clear()
	texture_peak = 0
	phase = label
	last_us = Time.get_ticks_usec()

func _end(extra := {}) -> void:
	var label := phase
	phase = ""
	# Godot truncates Android log lines at 1023 bytes, below logcat's own limit.
	for i in range(0,intervals.size(),96):
		_log("frames", {"us":Array(intervals.slice(i,i+96))})
	extra["count"] = intervals.size()
	extra["name"] = label
	extra["texture_bytes"] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
	extra["texture_peak_bytes"] = texture_peak
	extra["draw_calls"] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	extra["atlas_count"] = 0
	for i in range(1,23):
		if ResourceLoader.has_cached("res://assets/ink/cards%d.webp"%i):
			extra["atlas_count"] += 1
	_log("end",extra)

func _hold(ms: int) -> void:
	var until := Time.get_ticks_msec()+ms
	while Time.get_ticks_msec()<until:
		await get_tree().process_frame

func _menu():
	var menu = load("res://menu.tscn").instantiate()
	menu.store = menu.Store.new(":memory:")
	add_child(menu)
	return menu

func _run() -> void:
	await get_tree().process_frame
	running = true
	_log("device", {"resolution":str(DisplayServer.window_get_size()),
		"refresh_hz":DisplayServer.screen_get_refresh_rate(), "renderer":RenderingServer.get_video_adapter_name(),
		"engine":Engine.get_version_info().string})
	_begin("menu_open")
	var menu = _menu()
	await get_tree().process_frame
	_end()
	_begin("menu")
	await _hold(3200)
	_end()
	_begin("catalog")
	var switches := []
	menu.catalog_button.pressed.emit()
	var gallery = menu.overlay
	for i in range(ceili(float(gallery.ids.size())/gallery.PER_PAGE)):
		var before := intervals.size()
		if i:
			gallery._turn(1)
		await get_tree().process_frame
		_check(gallery.entries.get_child_count()==mini(gallery.PER_PAGE,gallery.ids.size()-i*gallery.PER_PAGE),"page size")
		if intervals.size()>before:
			switches.append(intervals[before])
		await _hold(450)
	_check(gallery.ids.size()==100 and gallery.next.disabled,"catalog traversal")
	gallery._view(gallery.ids.size()-1)
	await _hold(500)
	_check(gallery.preview.illustration!=null,"card detail")
	_end({"page_us":switches})
	menu._back()
	menu._back()
	await get_tree().process_frame
	_begin("characters")
	menu.character_button.pressed.emit()
	for id in menu.overlay.cards:
		menu.overlay.cards[id].pressed.emit()
		await _hold(430)
	_end()
	menu._back()
	menu.queue_free()
	await get_tree().process_frame
	for theme in ["lake","rain","dusk"]:
		await _table(theme)
	menu = _menu()
	await _hold(600)
	_begin("gallery_open")
	menu._gallery()
	await get_tree().process_frame
	_end()
	await _films(menu.overlay)
	_log("measured",{})
	# Readback blocks the GPU, so test decoded images only after timing ends.
	await _hold(1600)
	await _decode(menu.overlay)
	menu._back()
	await get_tree().process_frame
	_check(menu.overlay==null,"gallery close")
	running = false
	_log("done",{"failures":failures})
	get_tree().quit(int(failures>0))

func _table(theme: String) -> void:
	_begin(theme+"_open")
	var scenery = load("res://ui/table_scenery.gd")
	scenery.selected = theme
	scenery.animated = true
	scenery.current = scenery.texture_for(theme)
	var table = load("res://table.tscn").instantiate()
	table.store = table.Store.new(":memory:")
	add_child(table)
	await get_tree().process_frame
	_end()
	# Same legal midgame as table_midgame.gd. Exclude the fixture setup.
	var g = table.game
	g.rng.seed = 219
	g.number = 0
	table._new_hand()
	for i in 56:
		_check(g.discard(g.drawn),"midgame discard")
		g.resolve({})
		table.motion.reset()
	table._refresh()
	await _hold(550)
	_check(table.felt.weather.theme_id==theme,"table scenery")
	_begin(theme+"_idle")
	await _hold(2500)
	_end()
	_begin(theme+"_turn")
	var tile = table.controls.get_children().filter(func(c): return c is Button and c.has_meta("hand_index")).back()
	table._discard(tile)
	if tile.armed:
		table._discard(tile)
	var deadline := Time.get_ticks_msec()+15000
	var seats := []
	while Time.get_ticks_msec()<deadline:
		var kind = table.motion.kind()
		if kind==table.motion.Kind.DISCARD and not seats.has(g.turn):
			seats.append(g.turn)
		if kind==table.motion.Kind.IDLE:
			if g.phase==g.Phase.CLAIM and not table.local_claims.is_empty():
				table._resolve({})
			elif g.turn==0 and g.phase==g.Phase.DISCARD:
				break
		await get_tree().process_frame
	_check(seats==[0,1,2,3] and g.drawn>=0 and g.turn==0,"return to player after three bots")
	_end({"discards":seats,"motion_paused":table.felt.weather.get("motion_paused")==true})
	if theme=="rain":
		_begin("skills")
		var characters = load("res://game/characters.gd")
		for id in characters.RULES:
			var rule: Dictionary = characters.RULES[id]
			table.motion.show_technique(id,rule.kind,rule.name,[],[],[13])
			table._capture_frame()
			table._refresh()
			while not table.motion.actions_ready():
				await get_tree().process_frame
		_end()
		await _settlement(table)
	table.queue_free()
	await get_tree().process_frame

func _settlement(table) -> void:
	var g = table.game
	g.number = 0
	table._new_hand()
	table.motion.reset()
	g.turn = 0
	g.wildcard = 33
	g.opening_draw = false
	g.flowers[0] = []
	g.drawn = 30
	g.hands[0] = [0,0,0,3,3,3,10,10,10,25,25,25,30,30]
	_check(g.self_win(),"four concealed pungs fixture")
	table._refresh()
	var result = table.settlement
	var index: int = result.names.find("四暗刻")
	_check(index>=0 and not result.has_feature("碰碰和"),"actual counted fan")
	_begin("settlement")
	result.advance(result.fan_starts[index]+0.01)
	await _hold(950)
	var player = result.feature.player
	_check(player!=null and player.is_playing() and player.stream_position>0,"settlement video")
	await _hold(1400)
	_end()
	result.finish()
	_check(player==null or player.stream==null,"release video after skip")

func _films(gallery) -> void:
	for group in gallery.GROUPS.size():
		gallery._group(group)
		gallery.sequence = true
		for i in gallery.titles.size():
			var title: String = gallery.titles[i]
			_begin("film_"+title)
			var duration: float = gallery.film_time
			var limit := Time.get_ticks_msec()+10000
			var position := 0.0
			var advanced := Time.get_ticks_usec()
			var gap := 0
			while gallery.active==i and not gallery.ended and Time.get_ticks_msec()<limit:
				var now := Time.get_ticks_usec()
				gap = maxi(gap,now-advanced)
				if gallery.player.stream_position>position:
					position = gallery.player.stream_position
					advanced = now
				await get_tree().process_frame
			_end({"source_s":duration,"position_s":position,"playhead_gap_us":gap})
			_check(position>duration-0.45 and not gallery.fallback.visible,"playback "+title)
		_check(gallery.ended and not gallery.sequence,"end of playlist")

func _decode(gallery) -> void:
	for group in gallery.GROUPS.size():
		gallery._group(group)
		for i in gallery.titles.size():
			gallery._play(i)
			var hashes := []
			for ms in [350,550]:
				await _hold(ms)
				var image: Image = gallery.player.get_video_texture().get_image()
				_check(image!=null and image.get_size()==Vector2i(1440,900),"decoded frame size")
				if image:
					hashes.append(hash(image.get_data()))
			_check(hashes.size()==2 and hashes[0]!=hashes[1],"moving frames "+gallery.titles[i])
			_log("decoded",{"name":gallery.titles[i],"hashes":hashes})
