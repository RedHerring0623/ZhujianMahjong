extends "res://ui/teahouse/widgets.gd"

const Cards = preload("res://game/augments.gd")
var hub
var options := {}
var title: LineEdit
var password: LineEdit
var edit := false
var locked := false
var clear_pin := false
var previous := ""
var confirm: Button
var error: Label

func setup(host, existing: Dictionary) -> void:
	hub = host
	edit = not existing.is_empty()
	locked = existing.get("locked",false)
	previous = existing.get("code","")
	var x := 234.0
	var right := size.x-44
	var w := right-x
	var step := 89.0
	var y := 112.0
	var h := 74 if mobile else 64
	var offset := (h-52)/2.0
	var captions := ["房间名称","房间类型","谁能看到","房间密码","角色模式","人机难度"]
	for i in captions.size():
		txt(self,captions[i],Rect2(52,y+i*step+offset,174,52),28 if mobile else 25,GOLD)
	title = field(self,"默认使用你的昵称",Rect2(x,y,w,h),16)
	title.text = existing.get("title","")
	title.text_submitted.connect(func(_v): title.release_focus())
	options = {"private":bool(existing.get("private",false)), "modded":existing.has("modset"),
		"characters":bool(existing.get("characters",false)), "bot_level":int(existing.get("bot_level",0))==1}
	var unavailable: bool = Cards.signature.is_empty() or hub.session.data.get("augment_api",0)!=Cards.Packs.API
	_select("modded",["普通 · 计分","扩展 · 不计分"],Rect2(x,y+step,w,h),edit,unavailable and not edit)
	_select("private",["全服可见","私人 · 不列出"],Rect2(x,y+step*2,w,h))
	password = field(self,"留空沿用密码" if locked else "可选 · 4 至 12 位数字或字母",Rect2(x,y+step*3,w-(162 if locked else 0),h),12,true)
	password.text_submitted.connect(func(_v): password.release_focus())
	if locked:
		var clear := btn(self,"移除密码",Rect2(right-148,y+step*3,148,h),func(): pass,"normal")
		clear.pressed.connect(func():
			clear_pin = not clear_pin
			clear.text = "保留密码" if clear_pin else "移除密码"
			password.editable = not clear_pin
			password.clear()
			password.placeholder_text = "将移除密码" if clear_pin else "留空沿用密码")
	_select("characters",["关闭","开启"],Rect2(x,y+step*4,w,h))
	_select("bot_level",["一般","困难"],Rect2(x,y+step*5,w,h))
	error = txt(self,"",Rect2(49,633,size.x-98,52),23 if mobile else 19,FAINT,MIDDLE)
	if edit:
		error.text = "修改角色模式或人机难度后，其他玩家需要重新准备"
	elif unavailable:
		error.text = "五局海克斯　·　安装匹配的扩展包后可创建扩展房"
	else:
		error.text = "五局海克斯　·　前三局各选一张海克斯"
	confirm = btn(self,"保存设置" if edit else "创建房间",Rect2(size.x*0.5-212,693,424,76),_save,"gold","ready" if edit else "plus",29)

func _select(key: String, choices: Array, rect: Rect2, freeze := false, unavailable := false) -> void:
	var pair := []
	var width := (rect.size.x-12)*0.5
	for i in range(2):
		var select := func():
			options[key] = i==1
			for j in range(2):
				button_style(pair[j],"selected" if i==j else "normal")
		var b := btn(self,choices[i],Rect2(rect.position.x+i*(width+12),rect.position.y,width,rect.size.y),
			select,"selected" if options[key]==(i==1) else "normal")
		b.disabled = (freeze and options[key]!=(i==1)) or (unavailable and i==1)
		pair.append(b)

func _save() -> void:
	var body := {"title":title.text.strip_edges(),"private":options.private,
		"characters":options.characters,"bot_level":int(options.bot_level)}
	if not password.text.is_empty() or clear_pin:
		body.room_password = password.text
	if edit:
		if hub.room.get("code","")!=previous:
			hub.close()
			return
		hub.act("settings",body)
	else:
		body.modded = options.modded
		hub.request("create",body)
