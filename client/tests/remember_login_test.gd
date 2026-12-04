extends SceneTree

# server/test_online.py supplies a disposable loopback server and runs each step in a fresh process.
const Online = preload("res://ui/online.gd")
const NAME := "测试玩家"
const PASSWORD := " 测试 pass-123！ "
var page: Online
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)

func _button(caption: String) -> Button:
	for node in page.page.find_children("*","Button",true,false):
		if node.text == caption:
			return node
	return null

func _checkbox() -> CheckBox:
	return page.page.find_children("*","CheckBox",true,false)[0]

func _settle() -> void:
	var deadline := Time.get_ticks_msec() + 6000
	while not page.pending.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	check(page.pending.is_empty(), "HTTP request timed out")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var step := args[1]
	if step == "cleanup":
		var cleared: bool = ClassDB.class_call_static(Online.LOGIN_STORE,"forget_login",args[0])
		quit(0 if cleared else 1)
		return
	page = Online.new()
	page.endpoint = args[0]
	root.add_child(page)
	page.interval.stop()
	match step:
		"register":
			_button("使用邀请码注册").pressed.emit()
			page.account = NAME
			page.secret = PASSWORD
			page.invite = args[2]
			_checkbox().button_pressed = true
			_button("注册并登录").pressed.emit()
			page.secret = "edit during request"
			await _settle()
			check(not page.token.is_empty(), "registration failed")
		"reopen":
			var fields := page.page.find_children("*","LineEdit",true,false)
			check(fields[0].text == NAME and fields[1].secret and fields[1].text == PASSWORD and _checkbox().button_pressed, "fresh login form did not restore credentials")
			check(ClassDB.class_call_static(Online.LOGIN_STORE,"read_login",page.endpoint+"/another").is_empty(), "unexpected credentials for another endpoint")
			page.secret = "incorrect password"
			_button("登录").pressed.emit()
			await _settle()
			check(page.token.is_empty(), "incorrect password accepted")
			page._restore_login()
			check(page.secret == PASSWORD, "failed login overwrote remembered password")
			_button("登录").pressed.emit()
			await _settle()
			if not page.data.is_empty():
				_button("退出账号").pressed.emit()
				await _settle()
				check(page.account == NAME and page.secret == PASSWORD, "logout did not restore login fields")
				_checkbox().button_pressed = false
				_button("登录").pressed.emit()
				await _settle()
				check(not page.token.is_empty(), "login without remembering failed")
			else:
				check(false, "remembered credentials did not log in")
		"forgotten":
			check(page.account.is_empty() and page.secret.is_empty() and not _checkbox().button_pressed, "credentials persisted after opting out")
	page.free()
	quit(1 if failures else 0)
