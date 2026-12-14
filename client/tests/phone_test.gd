extends SceneTree

const Phone = preload("res://ui/phone.gd")
const Menu = preload("res://menu.tscn")
const Online = preload("res://online.tscn")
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
	root.add_child(menu)
	await _settle()
	_controls_fit(menu)
	await _capture("menu")
	_button(menu,"番型鉴赏").pressed.emit()
	await _settle()
	_controls_fit(menu)
	check(menu.gallery.cards.size()==7,"all seven films available")
	await _capture("gallery")
	menu._back()
	await _settle()
	check(menu.gallery==null and _button(menu,"人机对战").visible,"return from gallery")
	menu.free()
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
	for i in range(4):
		online.data.room.members.append({"name":"青竹" if i==0 else "人机 %d" % i,"seat":i,"is_bot":i>0,"points":-120})
	online.render()
	await _settle()
	_controls_fit(online)
	check(not _button(online,"开始五局对战").disabled,"start with three bots")
	await _capture("room")
	online._back()
	await _settle()
	check(online.has_node("PhoneDialog"),"back from a room needs confirmation")
	_button(online,"留在房间").pressed.emit()
	check(not online.has_node("PhoneDialog"),"cancel preserves the room")
	online.free()
	await process_frame

func _run() -> void:
	Phone.active = true
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	for dimensions in [Vector2i(1280,720),Vector2i(1440,720),Vector2i(1600,720)]:
		root.size = dimensions
		await _settle()
		var view := Rect2(Vector2.ZERO,dimensions)
		for inset in [Rect2(77,0,dimensions.x-77,dimensions.y-22),Rect2(0,0,dimensions.x-93,dimensions.y)]:
			var transform := Phone.fit(view,inset)
			var fitted: Rect2 = transform*Rect2(Vector2.ZERO,Phone.BASE)
			check(inset.grow(1).encloses(fitted) and inset.get_center().is_equal_approx(fitted.get_center()),"asymmetric cutout")
		await _pages()
		print("Phone ",dimensions," → ",Phone.bounds())
		check(absf(Phone.bounds().size.x-900.0*dimensions.x/dimensions.y)<2,"expanded width")
	print("Phone UI: ",failures," failures.")
	quit(1 if failures else 0)
