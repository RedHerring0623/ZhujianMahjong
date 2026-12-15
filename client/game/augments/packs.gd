extends RefCounted

# Runtime input is restricted to bounded JSON and PNG data. No scripts, scenes,
# PCK mounting, dynamic library loading or caller-supplied resource paths.
const Catalog = preload("res://game/augments/catalog.gd")
const Spec = preload("res://game/augments/spec.gd")
const API := 1
const MAX_PACKS := 32
const MAX_CARDS := 128
const MAX_PACK_CARDS := 32
const MAX_JSON := 65536
const MAX_PNG := 1048576
const MAX_EDGE := 768
const MANIFEST := ["id","name","author","version","api_version","description","enabled","augments"]
const FIELDS := ["id","title","tier","color","rule","icon","group","effects"]

static func numeric_id(key: String) -> int:
	# Positive, exactly representable in PackedInt32Array and Godot JSON.
	return 100000 + key.sha256_text().left(7).hex_to_int()

static func _identifier(value: Variant) -> bool:
	if not value is String or value.is_empty() or value.length() > 40:
		return false
	for c in value:
		if not c in "abcdefghijklmnopqrstuvwxyz0123456789_-":
			return false
	return value[0] in "abcdefghijklmnopqrstuvwxyz"

static func _local_file(folder: String, relative: Variant, sub: String, suffix: String) -> String:
	if not relative is String or not relative.begins_with(sub+"/") or not relative.ends_with(suffix):
		return ""
	var name: String = relative.trim_prefix(sub+"/").trim_suffix(suffix)
	if not _identifier(name):
		return ""
	var base := DirAccess.open(folder)
	if not base or base.is_link(sub):
		return ""
	var child := DirAccess.open(folder.path_join(sub))
	if not child or child.is_link(name+suffix):
		return ""
	return folder.path_join(relative)

static func _read(path: String, max_bytes: int) -> PackedByteArray:
	if path.is_empty():
		return PackedByteArray()
	var file := FileAccess.open(path,FileAccess.READ)
	if file == null or file.get_length() > max_bytes:
		return PackedByteArray()
	return file.get_buffer(file.get_length())

static func _json(path: String, allowed: Array) -> Dictionary:
	var bytes := _read(path,MAX_JSON)
	if bytes.is_empty():
		return {"error":"找不到文件、文件为空或超过 64 KiB"}
	var parser := JSON.new()
	if parser.parse(bytes.get_string_from_utf8()) != OK:
		return {"error":"JSON 第 %d 行有误" % parser.get_error_line()}
	if not parser.data is Dictionary:
		return {"error":"根节点需为对象"}
	for key in parser.data:
		if key not in allowed:
			return {"error":"未知字段 "+str(key).left(48)}
	return {"data":parser.data}

static func _png(path: String) -> Dictionary:
	var raw := _read(path,MAX_PNG)
	if raw.size() < 33 or raw.slice(0,8).hex_encode() != "89504e470d0a1a0a" or raw.slice(12,16).get_string_from_ascii() != "IHDR":
		return {"error":"需要 1 MiB 以内的 PNG"}
	# Reject oversized images before decoding or allocating a texture.
	for offset in [16,20]:
		var side := raw.slice(offset,offset+4).hex_encode().hex_to_int()
		if side < 1 or side > MAX_EDGE:
			return {"error":"PNG 长边不能超过 %d 像素" % MAX_EDGE}
	var image := Image.new()
	if image.load_png_from_buffer(raw) != OK:
		return {"error":"PNG 无法解码"}
	var hash_ctx := HashingContext.new()
	hash_ctx.start(HashingContext.HASH_SHA256)
	hash_ctx.update(raw)
	return {"image":image,"hash":hash_ctx.finish().hex_encode()}

static func _card(folder: String, path: Variant, pack: String) -> Dictionary:
	var entry := _json(_local_file(folder,path,"augments",".json"),FIELDS)
	if entry.has("error"):
		return entry
	var row: Dictionary = entry.data
	if not _identifier(row.get("id")):
		return {"error":"卡片 id 无效"}
	if not row.has("color"):
		row.color = "#e7c887"
	var error := Catalog.validate(row)
	if not error.is_empty():
		return {"error":error}
	if not row.get("icon") is String:
		return {"error":"缺少 icon"}
	var compiled := Spec.compile_rules(row.get("effects"))
	if compiled.has("error"):
		return compiled
	if row.has("group"):
		if not _identifier(row.group):
			return {"error":"group 无效"}
		var group: String = pack+":"+row.group
		compiled.tags.append(group)
		compiled.conflicts.append(group)
	var key: String = pack+":"+row.id
	var data := Catalog.metadata(row,key)
	var fingerprint := JSON.stringify(row,"",true,true)
	if not Catalog.valid_ink(row.icon):
		var image := _png(_local_file(folder,row.icon,"icons",".png"))
		if image.has("error"):
			return image
		data.icon = "png:"+image.hash
		data.image = image.image
		fingerprint += image.hash
	return {"id":numeric_id(key),"data":data,"spec":compiled,"hash":fingerprint.sha256_text()}

static func _pack(folder: String, taken: Dictionary, names: Dictionary) -> Dictionary:
	var dir := DirAccess.open(folder)
	if not dir or dir.is_link("mod.json"):
		return {"error":"不允许链接到外部清单"}
	var entry := _json(folder.path_join("mod.json"),MANIFEST)
	if entry.has("error"):
		return entry
	var info: Dictionary = entry.data
	if not info.get("enabled",true) is bool:
		return {"error":"enabled 必须是布尔值"}
	if not info.get("enabled",true):
		return {"disabled":true}
	if not _identifier(info.get("id")) or info.id == "official":
		return {"error":"无效或保留的包 id"}
	if not Spec.integer(info.get("api_version"),API,API):
		return {"error":"需要 api_version %d" % API}
	if not Catalog.valid_text(info.get("name"),40) or not Catalog.valid_text(info.get("version"),24):
		return {"error":"请填写包名和版本"}
	if not info.get("augments") is Array or info.augments.size() < 1 or info.augments.size() > MAX_PACK_CARDS:
		return {"error":"每包需 1～%d 张卡" % MAX_PACK_CARDS}
	var cards := {}
	var titles := {}
	var digest := JSON.stringify(info,"",true,true)
	for path in info.augments:
		var card := _card(folder,path,info.id)
		if card.has("error"):
			return {"error":"%s：%s" % [str(path).left(64),card.error]}
		if taken.has(card.id) or cards.has(card.id) or names.has(card.data.title) or titles.has(card.data.title):
			return {"error":"重复的编号或名称 "+card.data.title}
		titles[card.data.title] = true
		cards[card.id] = card
		digest += card.hash
	return {"id":info.id,"name":info.name,"version":info.version,"hash":digest.sha256_text(),"cards":cards}

static func discover(root: String, official: Dictionary) -> Dictionary:
	var result := {"cards":{},"packs":{},"errors":[],"signature":""}
	var dir := DirAccess.open(root)
	if not dir:
		return result
	var names := {}
	for data in official.values():
		names[data.title] = true
	var accepted := {}
	for folder in dir.get_directories():
		if folder.begins_with(".") or dir.is_link(folder):
			continue
		if accepted.size() >= MAX_PACKS or result.cards.size() >= MAX_CARDS:
			result.errors.append("扩展数量超过上限")
			break
		var pack := _pack(root.path_join(folder),result.cards,names)
		if pack.has("disabled"):
			continue
		if pack.has("error"):
			result.errors.append(folder+" · "+pack.error)
			continue
		if accepted.has(pack.id) or result.cards.size()+pack.cards.size() > MAX_CARDS:
			result.errors.append(folder+" · 扩展包 ID 重复或超出卡片上限")
			continue
		accepted[pack.id] = pack
		for id in pack.cards:
			var card: Dictionary = pack.cards[id]
			result.cards[id] = card
			names[card.data.title] = true
	# Do not let platform-dependent directory order affect draws or saves.
	var keys := accepted.keys()
	keys.sort()
	result.cards = {}
	for key in keys:
		var pack: Dictionary = accepted[key]
		result.cards.merge(pack.cards)
		result.packs[key] = {"name":pack.name,"version":pack.version,"hash":pack.hash}
	if not keys.is_empty():
		result.signature = JSON.stringify(result.packs,"",true).sha256_text()
	return result
