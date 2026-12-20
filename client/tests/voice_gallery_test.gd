extends SceneTree

const Menu = preload("res://menu.tscn")
const Gallery = preload("res://ui/voice_gallery.gd")
const Store = preload("res://game/local_store.gd")
const Phone = preload("res://ui/phone.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL: ",message)
		failures += 1

func _capture(tag: String) -> void:
	if DisplayServer.get_name()=="headless" or "--captures" not in OS.get_cmdline_user_args(): return
	await process_frame
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://../build/character-qa/")
	DirAccess.make_dir_recursive_absolute(dir)
	check(root.get_texture().get_image().save_png(dir+tag+("-phone" if Phone.active else "")+".png")==OK,"capture "+tag)

func _run() -> void:
	set_meta("title_shown",true)
	var menu = Menu.instantiate()
	var db := Store.new(":memory:")
	check(db.set_enabled(Store.VOICES,false),"manual auditions remain available with local speech off")
	check(db.set_preferred_character(5),"save new selection")
	menu.store = db
	root.add_child(menu)
	await process_frame
	await _capture("menu-voices")
	var last := Rect2()
	for b in [menu.character_button,menu.history_button,menu.voice_button,menu.fans_button,menu.catalog_button,menu.settings_button]:
		check(Phone.bounds().encloses(b.get_rect()) and not last.intersects(b.get_rect()),"separate menu buttons "+str(b.name))
		last = b.get_rect()
	menu.voice_button.pressed.emit()
	var gallery: Gallery = menu.overlay
	check(gallery.role==5 and gallery.portraits.size()==5,"start on the saved profile")
	await _capture("voices")
	var count := 0
	for id in Gallery.Portrait.Characters.ROSTER:
		gallery.portraits[id].pressed.emit()
		check(gallery.playing==-1,"switching stops the previous voice")
		var prefix := gallery._prefix()
		var found := {}
		for section in Gallery.SECTIONS.size():
			gallery.tabs[section].pressed.emit()
			for suit in (4 if section==5 else 1):
				if section==5: gallery.suits[suit].pressed.emit()
				for i in gallery.rows:
					var b: BaseButton = gallery.rows[i]
					var code := Gallery.Lines.take(i)
					var entry := Gallery.Lines.line(prefix,i)
					check(not found.has(code) and not entry[1].is_empty(),"one row per recording "+code)
					found[code] = true
					check(Phone.bounds().encloses(b.get_rect()) and b.size.y>=70,"visible touch target")
					if id==5:
						check(entry.size()==3 and not entry[2].is_empty() and b.accessibility_name.contains(entry[2]),"bilingual entry "+code)
					b.pressed.emit()
					var player := gallery.speaker.player
					check(gallery.playing==i and player.playing and player.stream.resource_path==Gallery.Voice.path_for(prefix,code),"exact take "+prefix+code)
					check(is_equal_approx(player.volume_db,Gallery.Voice.BANKS[id].by_take[code][2]),"same level as match")
					count += 1
					if id==5 and i in [12,21,29,63]:
						await _capture("voices-"+code)
				await process_frame
		check(found.size()==64 and Gallery.Voice.BANKS[id].by_take.size()==64,"complete library for "+prefix)
	check(count==320,"five full voice banks")
	gallery.portraits[1].pressed.emit()
	check(gallery.section==5 and gallery.suit==3,"compare the same group across roles")
	await _capture("voices-honors")
	gallery.tabs[0].pressed.emit()
	gallery.play_group.pressed.emit()
	for i in 5:
		check(gallery.playing==i,"continuous playback order")
		gallery.speaker.player.stop()
		gallery._process(0.1)
	check(gallery.playing==-1 and not gallery.continuous,"automatic stop at group end")
	gallery.rows[1].pressed.emit()
	gallery.rows[1].pressed.emit()
	check(not gallery.speaker.player.playing,"same row stops")
	gallery.rows[1].pressed.emit()
	menu._back()
	check(not gallery.speaker.player.playing and menu.overlay==null and db.preferred_character()==5,"back is silent and auditions never change the selection")
	menu.free()
	await create_timer(0.5).timeout
	print("Voice gallery: %d exact takes, %d failures."%[count,failures])
	quit(int(failures>0))
