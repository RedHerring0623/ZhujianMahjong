extends RefCounted

const PATH := "res://game/augments/catalog.json"
const CUSTOM := "res://assets/augments/custom/"
const TIERS := ["silver","gold","prismatic"]
const MAX_TITLE := 10
const MAX_RULE := 88
const INK_COUNT := 100

# Original 14 four-panel sheets, a final half-sheet, then six images per sheet.
static func ink_sheet(number: int) -> int:
	return 1+(number-1)/4 if number<=58 else 16+(number-59)/6

static func valid_text(value: Variant, limit: int) -> bool:
	if not value is String or value.strip_edges().is_empty() or value.length() > limit:
		return false
	for i in value.length():
		if value.unicode_at(i) < 32:
			return false
	return true

static func valid_ink(icon: String) -> bool:
	if not icon.begins_with("ink:"):
		return false
	var n := icon.trim_prefix("ink:")
	return n.is_valid_int() and int(n) >= 1 and int(n) <= INK_COUNT

static func valid_identifier(value: Variant) -> bool:
	if not value is String or value.is_empty() or value.length() > 40:
		return false
	for c in value:
		if not c in "abcdefghijklmnopqrstuvwxyz0123456789_-":
			return false
	return value[0] in "abcdefghijklmnopqrstuvwxyz"

static func validate(row: Dictionary) -> String:
	if row.has("group") and not valid_identifier(row.group):
		return "group 无效"
	if not valid_text(row.get("title"),MAX_TITLE):
		return "名称需为 1～%d 个字符，不能换行" % MAX_TITLE
	if not valid_text(row.get("rule"),MAX_RULE):
		return "说明需为 1～%d 个字符，不能换行" % MAX_RULE
	if row.get("tier") not in TIERS:
		return "未知的稀有度"
	var color = row.get("color")
	if not color is String or color.length() != 7 or not color.begins_with("#") or not Color.html_is_valid(color):
		return "颜色需为 #RRGGBB"
	return ""

static func metadata(row: Dictionary, key: String) -> Dictionary:
	var data := {"key":key,"title":row.title,"rule":row.rule,"tier":TIERS.find(row.tier),
		"color":Color(row.color),"icon":row.icon}
	if row.has("group"):
		data.group = key.get_slice(":",0)+":"+row.group
	return data

static func official() -> Dictionary:
	var rows = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var cards := {}
	for row in rows:
		var id := int(row.id)
		var error := validate(row)
		if not error.is_empty() or cards.has(id):
			push_error("内置海克斯 %d 配置错误或重复：%s" % [id,error])
			continue
		cards[id] = metadata(row,"official:"+row.key)
	return cards
