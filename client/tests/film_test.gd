extends SceneTree

# Run with a real display and --fixed-fps 12 to additionally check decoded frames.
const Menu = preload("res://menu.tscn")
const Gallery = preload("res://ui/film_gallery.gd")
const Limit = preload("res://ui/limit_opening.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func _key(gallery: Gallery, code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = true
	gallery._input(key)

func _run() -> void:
	var menu := Menu.instantiate()
	menu.store = menu.Store.new(":memory:")
	root.add_child(menu)
	# The phone layout controller can be the last child of the menu.
	var entry: Button = menu.get_children().filter(func(child): return child is Button and child.text=="番型鉴赏").front()
	check(entry.text == "番型鉴赏" and entry.visible and not entry.disabled,"gallery accessible during the opening stroke")
	var landscape: Node = menu.title_art.get_parent()
	if DisplayServer.get_name() != "headless":
		check(menu.stamp == 0.0,"first entrance starts before the seal")
		check(landscape.find_children("*","AudioStreamPlayer",true,false).size() == 1,"one title cue")
	entry.pressed.emit()
	var gallery: Gallery = menu.overlay
	check(not entry.visible and gallery.cards.size() == Limit.FILMS.size(),"one cover per film")
	check(gallery.player.stream == Limit.FILMS["九莲宝灯"],"opens on the lotus scene")
	_key(gallery,KEY_LEFT)
	check(gallery.active == 6 and gallery.player.stream == Limit.FILMS["十三幺"],"step back across the first cover")
	_key(gallery,KEY_RIGHT)
	_key(gallery,KEY_SPACE)
	check(gallery.active == 0 and gallery.player.paused,"space pauses")
	gallery.cards[2].pressed.emit()
	check(gallery.active == 2 and not gallery.player.paused,"choosing a cover resets pause")
	gallery.play_all.pressed.emit()
	gallery.play_all.pressed.emit()
	check(not gallery.sequence and gallery.active == 0,"cancel continuous playback without changing film")
	await _playlist(gallery)
	_key(gallery,KEY_PAGEDOWN)
	check(gallery.cards.size()==6 and gallery.short_group and gallery.film_time==2.25,"switch to six short films")
	check(gallery.titles[0]=="四暗刻" and gallery.active==0 and not gallery.ended,"new group starts from its own first cover")
	_key(gallery,KEY_LEFT)
	check(gallery.active==5,"short films wrap within their group")
	_key(gallery,KEY_SPACE)
	check(gallery.player.paused,"pause a short film")
	gallery.replay_button.pressed.emit()
	check(not gallery.player.paused and gallery.player.is_playing(),"restart while paused")
	await _playlist(gallery)
	_key(gallery,KEY_PAGEDOWN)
	check(gallery.titles==["一色四同顺","一色四节高"] and gallery.tabs[2].button_pressed,
		"separate 48-fan group in presentation order")
	_key(gallery,KEY_LEFT)
	check(gallery.active==1 and gallery.film_time==2.25,"wrap only within the two matching films")
	await _playlist(gallery)
	_key(gallery,KEY_PAGEDOWN)
	check(gallery.cards.size()==7 and not gallery.short_group,"next group wraps to 88")
	_key(gallery,KEY_PAGEUP)
	check(gallery.cards.size()==2 and gallery.active==0 and gallery.tabs[2].button_pressed,"previous group wraps to 48")
	gallery.play_all.pressed.emit()
	gallery.tabs[1].pressed.emit()
	check(not gallery.sequence and gallery.active==0 and gallery.cards.size()==6,"group change cancels autoplay")
	gallery.tabs[0].pressed.emit()
	check(gallery.cards.size()==7 and gallery.player.stream==Limit.FILMS["九莲宝灯"],"return to the long films")
	_key(gallery,KEY_ESCAPE)
	check(entry.visible and gallery.player.stream == null,"leaving stops the film and restores the menu")
	await process_frame
	check(not is_instance_valid(gallery),"gallery freed")
	check(landscape.find_children("*","AudioStreamPlayer",true,false).is_empty(),"opening music stops on entering the gallery")
	menu.free()
	var returned := Menu.instantiate()
	returned.store = returned.Store.new(":memory:")
	root.add_child(returned)
	check(returned.stamp == 1.0 and returned.find_children("*","AudioStreamPlayer",true,false).is_empty(),"no title replay on reentry")
	returned.free()
	await process_frame
	print("Film gallery: ",failures," failures.")
	quit(1 if failures else 0)

func _playlist(gallery: Gallery) -> void:
	gallery.play_all.pressed.emit()
	for i in range(gallery.cards.size()):
		var title: String = gallery.titles[i]
		var film: VideoStream = gallery.Shorts.stream(title) if gallery.short_group else Limit.FILMS[title]
		check(gallery.active == i and film!=null and gallery.player.stream == film,"film selection "+title)
		check(gallery.Guide.NOTES.has(title),"fan note "+title)
		if DisplayServer.get_name() == "headless":
			gallery._finished()
			continue
		var initial: PackedByteArray
		var elapsed := 0.0
		var moved := false
		while gallery.active == i and not gallery.ended and elapsed < 6.0:
			await process_frame
			elapsed += gallery.get_process_delta_time()
			if gallery.active != i or gallery.ended or moved or elapsed < 0.6:
				continue
			if not initial.is_empty() and elapsed < 1.3:
				continue
			var frame := gallery.player.get_video_texture().get_image()
			if frame == null:
				continue
			check(frame.get_size()==Vector2i(1440,900),"frame size "+title)
			if initial.is_empty():
				initial = frame.get_data()
			else:
				moved = initial != frame.get_data()
		check(moved,"different decoded frames "+title)
		check(elapsed < 6,"automatic advance "+title)
		print("Decoded ",title," in ",snappedf(elapsed,0.01)," seconds.")
		if elapsed >= 6: break
	check(gallery.ended and not gallery.sequence,"playlist finishes once")
	gallery.replay_button.pressed.emit()
	check(not gallery.ended and gallery.active == gallery.cards.size()-1 and gallery.player.is_playing(),"replay current film")
