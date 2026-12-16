extends SceneTree

# Source project tool for the catalog, illustrations and draft probabilities.
const Cards = preload("res://game/augments.gd")
const Draft = preload("res://game/augments/draft.gd")
const Catalog = Cards.Catalog
const Choice = preload("res://ui/augment_choice.gd")
const Images = preload("res://ui/augment_art.gd")
const Ink = preload("res://ui/ink.gd")
const Art = preload("res://ui/art.gd")

var canvas := Control.new()
var odds_page := Control.new()
var destination := canvas
var odds_path := Draft.PATH
var original_odds := ""
var saved_odds := {}
var odds_fields := {}
var percentages := {}
var odds_status := Label.new()
var save_odds := Button.new()
var odds_dirty := false
var search := LineEdit.new()
var filter := OptionButton.new()
var list := ItemList.new()
var count := Label.new()
var identity := Label.new()
var title := LineEdit.new()
var tier := OptionButton.new()
var color := ColorPickerButton.new()
var rule := TextEdit.new()
var icon := OptionButton.new()
var preview := Choice.new()
var status := Label.new()
var choose_file := FileDialog.new()
var closing := ConfirmationDialog.new()
var save := Button.new()
var saved: Array
var edited: Array
var original: String
var index := 0
var refreshing := false
var imported := {}
var pending := {}
var target := Catalog.PATH
var asset_dir := Catalog.CUSTOM
var index_path := ProjectSettings.globalize_path("res://../modding/官方海克斯.md").simplify_path()
var original_index := ""

func _initialize() -> void:
	call_deferred("_open")

func _open() -> void:
	root.title = "竹间麻将 · 海克斯图鉴编辑器"
	root.content_scale_size = Vector2i(1440,900)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	auto_accept_quit = false
	root.close_requested.connect(_close)
	var args := OS.get_cmdline_user_args()
	original = FileAccess.get_file_as_string(target)
	original_odds = FileAccess.get_file_as_string(odds_path)
	saved_odds = Draft.settings()
	if args.has("--self-test"):
		target = "user://catalog-test.json"
		odds_path = "user://draft-test.json"
		_replace_file(odds_path,original_odds)
		asset_dir = "user://art-test/"
		index_path = "user://catalog-test.md"
		var copy := FileAccess.open(target,FileAccess.WRITE)
		copy.store_string(original)
		copy.close()
	if FileAccess.file_exists(index_path):
		original_index = FileAccess.get_file_as_string(index_path)
	saved = JSON.parse_string(original)
	for row in saved:
		row.id = int(row.id)
	edited = saved.duplicate(true)
	root.add_child(canvas)
	canvas.size = Vector2(1440,900)
	canvas.draw.connect(_paint)
	var theme := Theme.new()
	theme.default_font_size = 20
	theme.default_font = SystemFont.new()
	theme.default_font.font_names = PackedStringArray(["Microsoft YaHei UI","PingFang SC","Noto Sans CJK SC"])
	canvas.theme = theme
	_build()
	_select(0)
	_build_odds()
	if args.has("--write-list") or args.has("--check-list"):
		var ok := _save_index() if args.has("--write-list") else original_index.replace("\r\n","\n")==_markdown()
		print("官方清单已同步。" if ok else "清单不一致或写入失败，请检查 modding/官方海克斯.md。")
		quit(int(not ok))
		return
	if args.has("--self-test"):
		await process_frame
		if args.has("--capture") and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../build/mod-tests/editor.png"))
			_show_odds(true)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../build/mod-tests/draft.png"))
			_show_odds(false)
		_test()

func _paint() -> void:
	canvas.draw_texture_rect(Ink.LAKE,Rect2(0,0,1440,900),false,Color(0.45,0.58,0.62))
	canvas.draw_rect(Rect2(0,0,1440,900),Color("#03181ee0"))
	Ink.panel(canvas,Rect2(36,110,492,748),Ink.INK,Ink.LINE)
	Ink.panel(canvas,Rect2(550,110,854,748),Ink.INK,Ink.LINE)
	Ink.rule(canvas,Vector2(970,713),388,Ink.LINE)

func _place(node: Control, x: int, y: int, w: int, h: int) -> void:
	node.position = Vector2(x,y)
	node.size = Vector2(w,h)
	destination.add_child(node)

func _label(text: String, x: int, y: int, w: int, pt := 19, ink := Art.DIM, node := Label.new()) -> void:
	node.text = text
	node.add_theme_color_override("font_color",ink)
	node.add_theme_font_size_override("font_size",pt)
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_place(node,x,y,w,44)

func _button(text: String, x: int, y: int, w: int, callback: Callable, b := Button.new()) -> void:
	b.text = text
	b.pressed.connect(callback)
	for state in ["normal","hover","pressed","focus","disabled"]:
		b.add_theme_stylebox_override(state,Ink.skin(state,b in [save,save_odds]))
	b.add_theme_color_override("font_color",Ink.INK if b in [save,save_odds] else Ink.PAPER)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_place(b,x,y,w,50)

func _build() -> void:
	_label("竹间  /  海克斯图鉴",39,33,480,34,Ink.PAPER)
	_label("卡面管理    ·    规则与编号只读",552,36,395,21,Ink.GOLD)
	_button("选卡概率",985,34,192,_show_odds.bind(true))
	_label("",1226,36,180,20,Ink.JADE,count)
	search.placeholder_text = "搜索名称、编号或说明"
	search.clear_button_enabled = true
	search.text_changed.connect(func(_v): _refresh_list())
	_place(search,58,136,285,48)
	filter.add_item("全部品质")
	for rank in Choice.RANK:
		filter.add_item(rank)
		tier.add_item(rank)
	filter.item_selected.connect(func(_i): _refresh_list())
	_place(filter,354,136,150,48)
	list.fixed_icon_size = Vector2i(84,56)
	list.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	list.add_theme_constant_override("v_separation",10)
	list.add_theme_constant_override("icon_margin",16)
	list.item_selected.connect(func(i): _select(list.get_item_metadata(i)))
	_place(list,58,207,446,622)
	_label("",579,134,780,18,Ink.JADE,identity)
	_label("名称",579,199,70)
	title.max_length = Catalog.MAX_TITLE
	title.text_changed.connect(_edit)
	_place(title,652,199,320,46)
	_label("品质",579,267,70)
	tier.item_selected.connect(_edit)
	_place(tier,652,267,140,46)
	_label("强调色",813,267,74)
	color.edit_alpha = false
	color.color_changed.connect(_edit)
	_place(color,891,267,81,46)
	_label("卡面说明",579,337,155)
	rule.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rule.text_changed.connect(_edit)
	_place(rule,579,387,393,130)
	_label("插画与悬浮图标",579,535,325)
	icon.fit_to_longest_item = false
	icon.item_selected.connect(_edit)
	_place(icon,579,589,212,49)
	_button("导入图片…",805,589,167,_browse)
	_label("支持 PNG、WebP，建议使用 3∶2 横图",579,647,420,17)
	preview.font = canvas.theme.default_font
	preview.card_id = 1
	_place(preview,1016,168,352,520)
	_label("",579,730,787,18,Ink.JADE,status)
	_button("还原当前卡",579,784,170,_revert)
	_button("保存卡面    Ctrl+S",1106,784,262,_save,save)
	choose_file.access = FileDialog.ACCESS_FILESYSTEM
	choose_file.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	choose_file.filters = PackedStringArray(["*.png,*.webp ; 插画"])
	choose_file.file_selected.connect(_import_image)
	canvas.add_child(choose_file)
	closing.dialog_text = "有未保存的修改，确定要放弃并关闭吗？"
	closing.ok_button_text = "放弃修改"
	closing.cancel_button_text = "继续编辑"
	closing.confirmed.connect(quit)
	canvas.add_child(closing)
	root.files_dropped.connect(func(files):
		if canvas.visible and not files.is_empty(): _import_image(files[0]))
	root.window_input.connect(func(event):
		if event is InputEventKey and event.pressed and event.ctrl_pressed and event.keycode == KEY_S:
			if odds_page.visible:
				_save_odds()
			else:
				_save())

func _show_odds(active: bool) -> void:
	canvas.visible = not active
	odds_page.visible = active
	root.gui_release_focus()

func _paint_odds() -> void:
	odds_page.draw_texture_rect(Ink.LAKE,Rect2(0,0,1440,900),false,Color("#738e95"))
	odds_page.draw_rect(Rect2(0,0,1440,900),Color("#03181ee0"))
	Ink.panel(odds_page,Rect2(36,112,1368,116),Ink.INK,Ink.LINE)
	for i in 3:
		Ink.panel(odds_page,Rect2(36+i*464,254,440,509),Ink.INK,Ink.LINE)
		Ink.rule(odds_page,Vector2(256+i*464,328),185,Ink.LINE)

func _probability_field(group: String, key: String, x: int, y: int) -> void:
	var field := LineEdit.new()
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.select_all_on_focus = true
	field.max_length = 9
	field.tooltip_text = "输入 0～100 的权重，填 0 关闭这一项"
	field.text_changed.connect(_update_odds)
	_place(field,x,y,90,42)
	odds_fields[group][key] = field
	var percent := Label.new()
	percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label("",x+96,y-1,89,19,Ink.JADE,percent)
	percentages[group][key] = percent

func _build_odds() -> void:
	root.add_child(odds_page)
	odds_page.size = canvas.size
	odds_page.theme = canvas.theme
	odds_page.draw.connect(_paint_odds)
	destination = odds_page
	_label("竹间  /  选卡概率",39,33,400,34,Ink.PAPER)
	_label("先抽首轮品质，再按对应列抽取二、三轮组合。全桌共用，开局后固定。",421,36,784,20,Ink.GOLD)
	_button("返回卡面",1221,34,182,_show_odds.bind(false))
	_label("首轮品质",69,132,176,25,Ink.PAPER)
	_label("权重  /  概率",70,171,177,17)
	for group in Draft.OPTIONS:
		odds_fields[group] = {}
		percentages[group] = {}
	for i in 3:
		var group: String = Catalog.TIERS[i]
		var tint: Color = Choice.TINTS[i]
		var x := 36+i*464
		var header_x := 321+i*365
		_label(Choice.RANK[i],header_x,147,96,25,tint)
		_probability_field("first",group,header_x+105,149)
		_label("首轮  "+Choice.RANK[i],x+29,272,388,25,tint)
		_label("第二轮",x+32,335,85,18)
		_label("第三轮",x+129,335,85,18)
		_label("权重",x+249,335,80,18)
		_label("组内概率",x+329,335,94,18)
		var y := 386
		for key in Draft.OPTIONS[group]:
			var pair: PackedStringArray = key.split("_")
			for j in 2:
				var rank := Catalog.TIERS.find(pair[j])
				_label(Choice.RANK[rank],x+37+j*97,y-1,82,20,Choice.TINTS[rank])
			_probability_field(group,key,x+224,y)
			y += 51
	_label("每组按权重占比计算概率，填 0 可关闭一项。右侧显示换算后的百分比。",39,783,937,19,Ink.PAPER)
	_label("",39,822,937,18,Ink.JADE,odds_status)
	_button("还原概率",974,798,145,_reset_odds)
	_button("保存概率    Ctrl+S",1143,798,259,_save_odds,save_odds)
	destination = canvas
	_reset_odds()
	_show_odds(false)

func _reset_odds() -> void:
	for group in odds_fields:
		for key in odds_fields[group]:
			odds_fields[group][key].text = str(saved_odds[group][key])
	_update_odds()

func _read_odds() -> Dictionary:
	var data := {}
	for group in odds_fields:
		data[group] = {}
		for key in odds_fields[group]:
			var input: String = odds_fields[group][key].text.strip_edges()
			data[group][key] = input.to_float() if input.is_valid_float() else -1.0
	return data

func _update_odds(_text := "") -> void:
	var data := _read_odds()
	var error := Draft.validate(data)
	for group in data:
		var total := 0.0
		for value in data[group].values():
			total += value
		for key in data[group]:
			var value: float = data[group][key]
			var valid := value>=0 and value<=100 and total>0 and is_finite(total)
			percentages[group][key].text = "%.2f%%"%(100.0*value/total) if valid else "—"
			odds_fields[group][key].add_theme_color_override("font_color",Ink.PAPER if valid else Color("#ffae93"))
	odds_dirty = data!=saved_odds
	save_odds.disabled = not odds_dirty or not error.is_empty()
	odds_status.add_theme_color_override("font_color",Ink.JADE if error.is_empty() else Color("#ffae93"))
	odds_status.text = error if not error.is_empty() else ("概率已修改，尚未保存" if odds_dirty else "保存后对新开的对局生效。当前对局保留开局抽出的组合。")

func _save_odds() -> void:
	_update_odds()
	if save_odds.disabled:
		return
	var data := _read_odds()
	var content := JSON.stringify(data,"\t",false,true)+"\n"
	if FileAccess.get_file_as_string(odds_path)!=original_odds:
		odds_status.text = "概率文件已被外部修改，请重新打开工具以免覆盖"
	elif not _replace_file(odds_path,content):
		odds_status.text = "无法写入概率文件，请检查目录权限"
	else:
		saved_odds = data
		original_odds = content
		_update_odds()
		odds_status.text = "已保存选卡概率。联机请同步服务端的 draft.json。"

func _close() -> void:
	if edited != saved or odds_dirty:
		closing.popup_centered()
	else:
		quit()

func _message(value: String, error := false) -> void:
	status.text = value
	status.add_theme_color_override("font_color",Color("#ffae93") if error else Ink.JADE)

func _texture(row: Dictionary) -> Texture2D:
	if imported.has(row.icon):
		return imported[row.icon]
	if Catalog.valid_ink(row.icon):
		return Images.ink(int(row.icon.trim_prefix("ink:")))
	return Images.icon(row.id)

func _refresh_list() -> void:
	var previous := list.get_v_scroll_bar().value
	var query := search.text.strip_edges()
	list.clear()
	var dirty := 0
	for i in edited.size():
		var row: Dictionary = edited[i]
		var rank := Catalog.TIERS.find(row.tier)
		if saved[i] != row:
			dirty += 1
		if filter.selected and rank+1 != filter.selected:
			continue
		if not query.is_empty() and ("%02d %s %s %s" % [row.id,row.key,row.title,row.rule]).findn(query) < 0:
			continue
		var item := list.add_item("%02d   %s    %s%s" % [row.id,Choice.RANK[rank],row.title," *" if row != saved[i] else ""],_texture(row))
		list.set_item_metadata(item,i)
		list.set_item_custom_fg_color(item,Choice.TINTS[rank])
		if i == index:
			list.select(item)
	list.get_v_scroll_bar().set_deferred("value",previous)
	count.text = "%d / %d 张" % [list.item_count,edited.size()]
	save.disabled = dirty == 0
	_message("已修改 %d 张，星号表示尚未保存" % dirty if dirty else "保存后重启游戏生效。插画、名称与说明可在此预览。")

func _select(i: int) -> void:
	index = i
	refreshing = true
	var row: Dictionary = edited[i]
	identity.text = "NO. %02d     /     official:%s" % [row.id,row.key]
	title.text = row.title
	rule.text = row.rule
	color.color = Color(row.color)
	tier.select(Catalog.TIERS.find(row.tier))
	icon.clear()
	for n in range(1,Catalog.INK_COUNT+1):
		icon.add_item("水墨图集  %02d" % n)
		icon.set_item_metadata(n-1,"ink:%d" % n)
	if Catalog.valid_ink(row.icon):
		icon.select(int(row.icon.trim_prefix("ink:"))-1)
	else:
		icon.add_item("自定义图片")
		icon.set_item_metadata(icon.item_count-1,row.icon)
		icon.select(icon.item_count-1)
	refreshing = false
	_edit()

func _edit(_arg = null) -> void:
	if refreshing:
		return
	var row: Dictionary = edited[index]
	row.title = title.text
	row.tier = Catalog.TIERS[tier.selected]
	row.color = "#"+color.color.to_html(false)
	row.rule = rule.text
	row.icon = icon.get_selected_metadata()
	preview.present(Catalog.metadata(row,row.key),_texture(row))
	_refresh_list()
	var error := Catalog.validate(row)
	if not error.is_empty():
		_message(error,true)

func _revert() -> void:
	edited[index] = saved[index].duplicate()
	_select(index)

func _browse() -> void:
	choose_file.popup_centered_ratio(0.76)

func _import_image(path: String) -> void:
	var ext := path.get_extension().to_lower()
	if ext not in ["png","webp"]:
		_message("请选择 PNG 或 WebP 文件",true)
		return
	var data := FileAccess.get_file_as_bytes(path)
	var image := Image.new()
	var err := image.load_png_from_buffer(data) if ext == "png" else image.load_webp_from_buffer(data)
	if err != OK or maxi(image.get_width(),image.get_height()) > 4096:
		_message("图片无法读取，或长边超过 4096 像素",true)
		return
	var filename := "%s-%s.%s" % [edited[index].key,FileAccess.get_sha256(path).left(16),ext]
	imported[filename] = ImageTexture.create_from_image(image)
	pending[filename] = data
	edited[index].icon = filename
	_select(index)

func _cell(value: String) -> String:
	var result := value.xml_escape()
	for token in ["\\","|","[","]","*","_","`","~"]:
		result = result.replace(token,"\\"+token)
	return result

func _markdown() -> String:
	var rows := saved.duplicate()
	rows.sort_custom(func(a,b): return a.id < b.id)
	var counts := [0,0,0]
	var table := PackedStringArray()
	for row in rows:
		var rank := Catalog.TIERS.find(row.tier)
		counts[rank] += 1
		var path: String = "augments/custom/"+row.icon
		if Catalog.valid_ink(row.icon):
			var number := int(row.icon.trim_prefix("ink:"))
			path = "ink/cards%d.webp" % Catalog.ink_sheet(number)
		table.append("| %02d | `%s` | %s | %s | [`%s`](../client/assets/%s) | `%s` | %s |" % [
			row.id,row.key,_cell(row.title),Choice.RANK[rank],row.icon,path,row.color,_cell(row.rule)])
	var header := "# 官方海克斯清单\n\n"
	header += "共 %d 张，白银 %d 张，黄金 %d 张，棱彩 %d 张。按存档编号排序。点击插画编号可以查看对应的图集或自定义原图。\n\n" % [rows.size(),counts[0],counts[1],counts[2]]
	header += "本表由项目内的 [海克斯管理工具](../海克斯管理.cmd) 根据 [卡面目录](../client/game/augments/catalog.json) 生成。"
	header += "效果以 [内置规则](../client/game/augments/rules.json) 为准，按下表中的键查找。\n\n"
	header += "| ID | 键 | 名称 | 稀有度 | 插画 | 强调色 | 卡面说明 |\n| ---: | --- | --- | --- | --- | --- | --- |\n"
	return header+"\n".join(table)+"\n"

func _replace_file(path: String, content: String) -> bool:
	var tmp := path+".tmp"
	var output := FileAccess.open(tmp,FileAccess.WRITE)
	if output == null or not output.store_string(content):
		return false
	output.close()
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp),ProjectSettings.globalize_path(path)) == OK

func _save_index() -> bool:
	var current := FileAccess.get_file_as_string(index_path) if FileAccess.file_exists(index_path) else ""
	if current != original_index:
		return false
	var content := _markdown()
	if content != current and not _replace_file(index_path,content):
		return false
	original_index = content
	return true

func _save() -> void:
	if edited == saved:
		return
	if FileAccess.get_file_as_string(target) != original:
		_message("目录文件已被外部修改，请重新打开工具以免覆盖",true)
		return
	var names := []
	for row in edited:
		var error := Catalog.validate(row)
		if row.title in names:
			error = "名称重复"
		if not error.is_empty():
			_message("第 %d 张：%s" % [row.id,error],true)
			return
		names.append(row.title)
	for row in edited:
		if not pending.has(row.icon):
			continue
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(asset_dir))
		var image := FileAccess.open(asset_dir+row.icon,FileAccess.WRITE)
		if image == null or not image.store_buffer(pending[row.icon]):
			_message("无法保存图片，请检查目录权限与磁盘空间",true)
			return
		image.close()
	var content := JSON.stringify(edited,"\t",false)+"\n"
	if not _replace_file(target,content):
		_message("无法替换目录文件，请检查目录权限",true)
		return
	original = content
	saved = edited.duplicate(true)
	pending.clear()
	_refresh_list()
	if not _save_index():
		_message("卡面已保存。清单被外部修改或无法写入，请检查后运行 --write-list。",true)
		return
	_message("已保存卡面并同步清单。重启游戏后生效，新导入的图片请一并提交。")

func _test() -> void:
	var failures := []
	_show_odds(true)
	if odds_dirty or odds_fields.first.size()!=3 or percentages.gold.size()!=7 or not Draft.validate(saved_odds).is_empty():
		failures.append("probability editor initial values")
	for field in odds_fields.first.values():
		field.text = "0"
	_save_odds()
	if not save_odds.disabled or FileAccess.get_file_as_string(odds_path)!=original_odds:
		failures.append("reject empty probability group")
	odds_fields.first.gold.text = "18.9"
	_save_odds()
	var actual: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(odds_path))
	if odds_dirty or actual.first.gold!=18.9 or percentages.first.gold.text!="100.00%":
		failures.append("fractional odds and normalization")
	odds_fields.first.gold.text = "-1"
	_update_odds()
	if not save_odds.disabled:
		failures.append("reject negative weight")
	_reset_odds()
	odds_fields.first.silver.text = "80"
	_replace_file(odds_path,"external")
	_save_odds()
	if FileAccess.get_file_as_string(odds_path)!="external":
		failures.append("probability file conflict protection")
	_show_odds(false)
	if list.item_count != saved.size() or saved.size() != Cards.official_ids.size():
		failures.append("initial list")
	filter.select(1)
	_refresh_list()
	if list.item_count != saved.filter(func(row): return row.tier == "silver").size():
		failures.append("tier filter")
	filter.select(0)
	for i in range(saved.size()):
		_select(i)
		if edited[i] != saved[i] or preview.illustration == null or preview.accessibility_name != saved[i].title:
			failures.append("preview %d" % i)
	search.text = "quick_start"
	_refresh_list()
	if list.item_count != 1:
		failures.append("filter")
	_select(0)
	title.text = ""
	_edit()
	_save()
	if FileAccess.get_file_as_string(target) != original:
		failures.append("invalid edit")
	_revert()
	title.text = "图鉴测试"
	tier.select(0)
	_edit()
	_import_image("res://assets/ink/brush.png")
	_save()
	var result: Array = JSON.parse_string(FileAccess.get_file_as_string(target))
	if result[0].title != "图鉴测试" or result[0].tier != "silver" or not FileAccess.file_exists(asset_dir+result[0].icon):
		failures.append("save")
	var doc := FileAccess.get_file_as_string(index_path)
	if doc != _markdown() or not doc.contains("图鉴测试 | 白银") or not doc.contains(result[0].icon):
		failures.append("markdown index")
	if not _replace_file(index_path,"external") or _save_index() or FileAccess.get_file_as_string(index_path)!="external":
		failures.append("index conflict protection")
	title.text = "目录竞争测试"
	_edit()
	_replace_file(target,"external")
	_save()
	if FileAccess.get_file_as_string(target)!="external":
		failures.append("catalog conflict protection")
	print("Catalog editor checks: ",failures.size()," failures. ",failures)
	quit(int(not failures.is_empty()))
