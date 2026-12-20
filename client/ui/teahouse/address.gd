extends "res://ui/teahouse/widgets.gd"

# Store only the selected origin. Windows credentials use an independent key per origin.
const PATH := "user://teahouse_server.cfg"
var session
var url: LineEdit
var result: Label
var test: Button
var probe: HTTPRequest

static func normalize(value: String) -> String:
	var address := value.strip_edges().trim_suffix("/").to_lower()
	var origin := RegEx.create_from_string("^(https?)://(\\[[a-f0-9:.]+\\]|[a-z0-9.-]+)(?::([0-9]{1,5}))?$").search(address)
	if not origin: return ""
	var host := origin.get_string(2)
	var port := origin.get_string(3)
	if port and (int(port)<1 or int(port)>65535): return ""
	if host.begins_with("["):
		var ip := host.substr(1,host.length()-2)
		if not ip.contains(":") or not ip.is_valid_ip_address(): return ""
	elif not host.is_valid_ip_address():
		var dns := host.trim_suffix(".")
		if dns.is_empty() or dns.length()>253 or dns.get_slice(".",dns.get_slice_count(".")-1).is_valid_int(): return ""
		for part in dns.split("."):
			if part.length()<1 or part.length()>63 or part.begins_with("-") or part.ends_with("-"):
				return ""
	return address

static func read(path: String, baked: String) -> String:
	if not FileAccess.file_exists(path): return baked
	var file := ConfigFile.new()
	if file.load(path)!=OK or file.get_value("online","default","")!=baked: return baked
	var value = file.get_value("online","address","")
	var selected := normalize(value) if value is String else ""
	return selected if selected else baked

static func save(path: String, baked: String, selected: String) -> Error:
	if normalize(selected)=="": return ERR_INVALID_PARAMETER
	var file := ConfigFile.new()
	file.set_value("online","default",baked)
	file.set_value("online","address",normalize(selected))
	return file.save(path)

func setup(client) -> void:
	session = client
	size = Vector2(860,606)
	position = (Phone.BASE-size)*0.5
	box(self,Rect2(Vector2.ZERO,size),Color("#08272bfa"))
	txt(self,"联机服务器",Rect2(46,20,460,79),45,GOLD,LEFT,true)
	btn(self,"返回登录",Rect2(617,23,194,74),session.configure_server.bind(false),"normal","back")
	txt(self,"服务器地址",Rect2(48,133,268,47),27,PAPER)
	btn(self,"使用默认地址",Rect2(552,108,260,72),_reset,"flat","refresh",23)
	url = field(self,"例如 https://example.com:8080",Rect2(48,187,764,80),320)
	url.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_URL
	url.accessibility_name = "服务器地址"
	url.text = session.endpoint
	url.text_changed.connect(_edited)
	url.text_submitted.connect(func(_text): _test())
	result = txt(self,"",Rect2(48,281,764,74),24,FAINT)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var note := txt(self,"账号和战绩由各服分别保存。请只连接可信的服务器，公网请用 HTTPS 地址。",Rect2(48,363,764,91),24 if mobile else 22,PAPER)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	test = btn(self,"测试连接",Rect2(48,478,292,84),_test,"normal","refresh",26)
	btn(self,"保存并返回",Rect2(361,478,450,84),_save,"gold","ready",28)
	_edited(url.text)

func _reset() -> void:
	url.text = session.default_endpoint
	_edited(url.text)

func _edited(value: String) -> void:
	if is_instance_valid(probe):
		probe.cancel_request()
		probe.queue_free()
		probe = null
		test.disabled = false
	var local := value.to_lower().begins_with("http://127.") or value.to_lower().begins_with("http://localhost") or value.to_lower().begins_with("http://[::1]")
	if local:
		_note("当前连接本机。跨设备联机请填服务器的局域网地址或域名。",GOLD)
	else:
		_note("请输入以 http:// 或 https:// 开头的地址，可包含端口。",FAINT)

func _note(message: String, color: Color) -> void:
	result.text = message
	result.add_theme_color_override("font_color",color)

func _validate() -> String:
	url.release_focus()
	var address := normalize(url.text)
	if address.is_empty():
		_note("请检查协议、主机和端口。地址不能含账号、路径或查询参数。",CORAL)
	return address

func _test() -> void:
	if is_instance_valid(probe): return
	var address := _validate()
	if not address: return
	test.disabled = true
	_note("正在检查服务状态…",FAINT)
	probe = HTTPRequest.new()
	add_child(probe)
	probe.max_redirects = 0
	probe.body_size_limit = 4096
	probe.timeout = 6.0
	probe.request_completed.connect(_tested.bind(probe),CONNECT_ONE_SHOT)
	if probe.request(address+"/health")!=OK:
		_tested(HTTPRequest.RESULT_CANT_CONNECT,0,PackedStringArray(),PackedByteArray(),probe)

func _tested(outcome: int, status: int, _headers: PackedStringArray, bytes: PackedByteArray, source: HTTPRequest) -> void:
	if probe!=source or not is_inside_tree(): return
	probe.queue_free()
	probe = null
	test.disabled = false
	var json := JSON.new()
	if outcome==HTTPRequest.RESULT_SUCCESS and status==200 and json.parse(bytes.get_string_from_utf8())==OK and json.data is Dictionary and json.data.get("ok")==true:
		_note("连接正常，可以保存并登录。",JADE)
	else:
		_note("未收到麻将服务的正常响应，请核对地址、端口和网络。",CORAL)

func _save() -> void:
	var address := _validate()
	if not address: return
	if save(session.server_file,session.default_endpoint,address)!=OK:
		_note("无法保存地址，请检查本机存储空间。",CORAL)
		return
	session.select_server(address)
