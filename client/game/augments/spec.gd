extends RefCounted

# API v1. Shared by the built-in catalog and data-only player packs.
# Each schema declares the hook and accepted arguments. Unknown fields fail closed.
const Catalog = preload("res://game/augments/catalog.gd")
const Guide = preload("res://game/fan_guide.gd")
const Item = preload("res://game/augments/item.gd")
# Each extra guaranteed wildcard multiplies the native division search space.
# Keep the same maximum as the official dragon + trick bag combination.
const MAX_GIFT_JOKERS := 2
const EARN := ["on_acquire","on_round_start","after_deal","before_draw","after_draw","on_discard",
	"on_listen","on_chow","on_pung","on_kong","on_meld","on_discard_claimed","on_round_end",
	"on_flower","on_other_discard","on_item","on_other_listen","on_other_meld","on_other_flower","on_table_flower"]
const SOURCE_EVENTS := ["on_other_discard","on_other_meld","on_other_flower","on_table_flower","on_other_listen",
	"on_chow","on_pung","on_discard_claimed","on_win"]
const FLOWER_EVENTS := ["on_flower","on_other_flower","on_table_flower"]
const MELDS := ["chow","pung","kong","added","concealed"]
const TECHNIQUES := ["river_complement","show_chow","guard_face","predict_wait","predict_suit"]
const DIVISION_KEYS := ["fan_any","fan_all","chosen_flush"]
const TRIGGERS := ["if","every","limit","per_tile","max","scope","distinct"]
const TILE_EVENTS := ["after_draw","on_discard","on_other_discard","on_chow","on_pung","on_kong",
	"on_discard_claimed","on_win","on_item","on_meld"]
const ACTIONS := {
	"extra_reroll":[["on_draft"],[],[]],
	"redraft":[["on_draft"],["start"],[]],
	"preserve_suits":[["on_draft"],[],[]],
	"pick":[["on_opening"],["mode"],["ranks"]],
	"give_tiles":[["on_opening"],["tiles"],["animation","if"]],
	"give_set":[["on_opening"],["count"],["if"]],
	"give_pairs":[["on_opening"],["count"],["if","pattern"]],
	"give_suit":[["on_opening"],["suit","count"],["lock","if"]],
	"carry":[["on_round_end"],[],[]],
	"reforge":[["after_deal"],[],["count","if"]],
	"exchange":[["after_deal"],["numbers","honors"],[]],
	"bench":[["before_draw"],[],[]],
	"final_exchange":[["before_draw"],["draw","count"],[]],
	"reorder":[["before_draw"],["count"],["if","take_first"]],
	"double_draw":[["before_draw"],[],[]],
	"guided_draw":[["before_draw"],[],[]],
	"majority_draw":[["before_draw"],["draws"],[]],
	"replace_suit":[["on_receive"],["suit"],[]],
	"pledge":[["after_deal"],["name"],[]],
	"seal_wildcard":[["on_claim"],[],["if"]],
	"pass_lock":[["on_claim"],["draws"],["if"]],
	"deny_win":[["on_claim"],[],["if"]],
	"self_draw_only":[["on_claim"],[],["if"]],
	"chow_from":[["on_claim"],["from"],["limit"]],
	"choose_wildcard":[["on_pung"],[],[]],
	"random_wildcard":[["on_discard_claimed","after_deal","after_draw","on_pung","on_chow"],[],["if","every","limit"]],
	"item":[["before_discard"],["kind","name","cooldown"],["if","limit","cost","modes","mode_if","mode_cost","warning","replay","drawn_only","unique_target"]],
	"prepare":[["after_deal","on_pung"],["kind","name"],["count","cost","if","every","limit","repeat"]],
	"choose_tail":[["on_kong"],["count"],[]],
	"withdraw_listen":[["before_discard"],["limit"],[]],
	"winning_draw":[["before_draw"],["draw"],[]],
	"inspect":[["before_discard"],["name"],[]],
	"reduce_wait":[["on_item"],["target","value"],[]],
	"risk":[["before_discard"],["mode"],["count","limit"]],
	"technique":[["before_discard"],["kind","name"],["draws","value","bonus_name"]],
	"collect_lines":[["on_discard"],["lines","value","max"],["same_suit"]],
	"clear_counter":[["on_round_end"],["name"],["if"]],
	"clear_bonus":[["on_round_end"],[],["if"]],
	"recommend":[["before_discard"],[],[]],
	"reveal":[["on_view"],[],[]],
	"add_bonus":[EARN,["value"],TRIGGERS],
	"add_counter":[EARN,["name","value"],TRIGGERS],
	"counter_fan":[["on_win"],["name","value"],["if"]],
	"suit_fan":[["on_win"],["suit","value"],["if"]],
	"add_fan":[["on_win"],["value"],["if"]],
	"multiply_fan":[["on_win"],["value"],["if"]]
}
# These capabilities each control a single shared area or phase for their owner.
const UNIQUE := ["carry","reforge","exchange","bench","final_exchange","reorder","double_draw",
	"guided_draw","majority_draw","self_draw_only","choose_wildcard","recommend","reveal","chow_from",
	"choose_tail","withdraw_listen","winning_draw","risk","inspect","reduce_wait","seal_wildcard","pass_lock","redraft","extra_reroll","technique"]
const PREDICATES := ["wall_lt","wall_gte","round_gte","draw_gte","dealer","listening",
	"self_draw","supplement","tile_suit","tile_rank","is_wildcard","winner","draw_game",
	"flower_gte","meld_kind","kong_draw","rob_kong","counter_gte","counter_lt","own_item",
	"draw_lt","draw_in","closed","fan_any","fan_all","wildcards_gte","wildcards_lt","seat_wind",
	"last_winner","higher_scores","tier_count","source_dealer","source_offset","flower_group",
	"meld_in","tile_kind","manual","pair_count","chosen_flush","chosen_suit","chosen_flower","accepted","hand_locked","passed_draw_gte","passed_draw_lt"]

static func integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and value >= low and value <= high and int(value) == value

# A guaranteed top draw cannot also be a forced suit draw or an exchange.
# Players may combine them when their active-draw windows do not overlap.
static func draw_conflict(chooser: Dictionary, other: Dictionary) -> bool:
	var order: Dictionary = chooser.get("reorder",{})
	if not order.get("take_first",false): return false
	var last: int = other.get("majority_draw",{}).get("draws",0)
	var stop: int = other.get("final_exchange",{}).get("draw",145)
	if last==0 and stop==145: return false
	var timing: Dictionary = order.get("if",{})
	var low := maxi(1,timing.get("draw_gte",1))
	var high := mini(144,timing.get("draw_lt",145)-1)
	if timing.has("draw_in"):
		return timing.draw_in.any(func(n): return n>=low and n<=high and (n<=last or n>=stop))
	return low<=high and (low<=last or high>=stop)

static func _counter_values(values: Variant) -> bool:
	if not values is Dictionary or values.is_empty():
		return false
	for name in values:
		if not Catalog.valid_text(name,6) or not integer(values[name],1,1000):
			return false
	return true

static func _valid_lines(lines: Variant) -> bool:
	if not lines is Array or lines.is_empty() or lines.size() > 16:
		return false
	var masks := {}
	for line in lines:
		if not line is Array or line.size() < 2 or line.size() > 9:
			return false
		var mask := 0
		for rank in line:
			if not integer(rank,1,9) or mask & (1 << int(rank)):
				return false
			mask |= 1 << int(rank)
		if masks.has(mask):
			return false
		masks[mask] = true
	return true

static func _valid_subset(array: Variant, allowed: Variant) -> bool:
	if not array is Array or array.is_empty() or array.size()>allowed.size():
		return false
	for entry in array:
		if not entry is String or entry not in allowed or array.count(entry)!=1:
			return false
	return true

static func _condition(event: String, conditions: Variant) -> String:
	if not conditions is Dictionary:
		return "if 必须是对象"
	for key in conditions:
		var value = conditions[key]
		if key not in PREDICATES:
			return "不支持条件 " + str(key)
		if key in ["self_draw","kong_draw","rob_kong","fan_any","fan_all","wildcards_gte","wildcards_lt","chosen_flush"] and event != "on_win":
			return key+" 仅用于 on_win"
		if key in ["source_dealer","source_offset"] and event not in SOURCE_EVENTS:
			return key+" 需要带来源的事件"
		if key=="manual" and event!="on_discard":
			return "manual 仅用于 on_discard"
		if key=="chosen_flower" and event not in FLOWER_EVENTS:
			return "chosen_flower 仅用于收花事件"
		if key=="accepted" and event not in ["on_claim","on_win","before_discard","before_draw","after_draw","on_listen","on_discard","on_item","on_round_end"]:
			return "accepted 只用于立约之后"
		if key == "supplement" and event != "after_draw":
			return "supplement 仅用于 after_draw"
		if key == "own_item" and event != "on_item":
			return "own_item 仅用于 on_item"
		if key in ["winner","draw_game"] and event != "on_round_end":
			return "winner / draw_game 仅用于 on_round_end"
		if key in ["tile_suit","tile_rank","is_wildcard","tile_kind","chosen_suit"] and event not in TILE_EVENTS:
			return key+" 需要带牌面的事件"
		if key in ["counter_gte","counter_lt"]:
			if not _counter_values(value): return "计数条件需为名称到正整数的映射"
		elif key in ["fan_any","fan_all"]:
			if not _valid_subset(value,Guide.NOTES): return "番型列表须为本桌番型名且不重复"
		elif key in ["seat_wind","higher_scores","source_offset","tier_count"]:
			if not integer(value,1 if key=="tier_count" else 0,3): return key+" 数值超出范围"
		elif key=="pair_count":
			if not integer(value,0,7): return "pair_count 应为 0～7"
		elif key=="flower_group":
			if event not in FLOWER_EVENTS or value not in ["seasons","plants"]: return "花牌分组需配合收花事件"
		elif key=="tile_kind":
			if value not in ["number","wind","dragon","honor","orphan"]: return "牌面分类无效"
		elif key=="meld_in":
			if event not in ["on_meld","on_kong","on_other_meld"] or not _valid_subset(value,MELDS):
				return "meld_in 需提供副露类型列表"
		elif key=="draw_in":
			if not value is Array or value.is_empty() or value.size()>12 or not value.all(func(n): return integer(n,1,144)):
				return "draw_in 需提供摸牌序号列表"
		elif key == "tile_suit":
			if not integer(value,0,3): return "tile_suit 需为 0～3"
		elif key == "tile_rank":
			if not integer(value,1,9): return "tile_rank 需为 1～9"
		elif key == "meld_kind":
			if event not in ["on_meld","on_kong","on_other_meld"] or value not in MELDS:
				return "meld_kind 需配合副露事件"
		elif key in ["wall_lt","wall_gte","round_gte","draw_gte","draw_lt","passed_draw_lt","passed_draw_gte","flower_gte","wildcards_gte","wildcards_lt"]:
			if not integer(value,0,144):
				return key+" 必须为 0～144 的整数"
		elif not value is bool:
			return key+" 必须为布尔值"
	return ""

static func _validate(e: Variant) -> String:
	if not e is Dictionary or not e.get("action") is String or not ACTIONS.has(e.action):
		return "未知 action"
	var schema: Array = ACTIONS[e.action]
	if e.get("on") not in schema[0]:
		return "不支持的触发时机 " + str(e.get("on"))
	for key in schema[1]:
		if not e.has(key):
			return "缺少字段 " + key
	for key in e:
		if key not in ["action","on"] and key not in schema[1] and key not in schema[2]:
			return "未知字段 " + str(key)
		match key:
			"tiles":
				if not e.tiles is Array or e.tiles.is_empty() or e.tiles.size() > 13:
					return "起手需 1～13 张牌"
				for tile in e.tiles:
					if not (tile is String and tile in ["wildcard","seat_wind"]) and not integer(tile,0,33):
						return "牌面需为 0～33、seat_wind 或 wildcard"
			"suit":
				if not integer(e.suit,0,2): return "suit 需为 0～2"
			"kind":
				if e.action == "technique":
					if e.kind not in TECHNIQUES: return "未知的出牌技能"
				elif e.action == "prepare":
					if e.kind not in ["choose","sequence","resuit","wildcard","make_pair","make_pung","copy","shift","within"]: return "调整类型无效"
				elif not e.kind is String or not Item.TARGETS.has(e.kind): return "道具种类无效"
			"modes":
				if not e.modes is Array or e.modes.is_empty() or e.modes.size()>4:
					return "需提供 1～4 个手牌操作"
				for mode in e.modes:
					if not mode is String or not Item.MODES.has(mode) or e.modes.count(mode)!=1:
						return "未知或重复的手牌操作"
			"mode_if","mode_cost":
				if not e[key] is Dictionary or e[key].is_empty() or not e.get("modes") is Array:
					return "按操作设置条件或费用需提供操作列表和非空映射"
				for mode in e[key]:
					if mode not in e.modes: return "条件或费用指向未提供的操作"
					if key=="mode_if" and not _condition(e.on,e[key][mode]).is_empty(): return "操作条件不合法"
					if key=="mode_cost" and (e.has("cost") or not _counter_values(e[key][mode])):
						return "操作费用无效或与公共费用重复"
			"repeat":
				if not integer(e.repeat,1,4): return "连续调整次数须在 1～4 之间"
			"warning":
				if not Catalog.valid_text(e.warning,24): return "使用提示需为 1～24 字"
			"start":
				if not integer(e.start,4,5): return "换卡须在第 4 或第 5 局开始"
			"target":
				if e.target not in ["self","others"]: return "冷却目标须为 self 或 others"
			"pattern":
				if e.pattern not in ["natural","same_rank","consecutive"]: return "赠对形式无效"
			"mode":
				if e.action=="pick":
					if e.mode not in ["suit","season"]: return "发牌前选择应为 suit 或 season"
				elif e.mode not in ["warn","probe","reveal"]: return "风险提示类型无效"
			"ranks":
				if not e.ranks is Array or e.ranks.is_empty() or e.ranks.size()>9 or e.mode!="suit":
					return "起手点数需配合选择花色"
				for rank in e.ranks:
					if not integer(rank,1,9) or e.ranks.count(rank)!=1: return "起手点数须为不重复的 1～9"
			"lines":
				if not _valid_lines(e.lines): return "连线需由不同的 1～9 点数组成，整条线不能重复"
			"from":
				if e.from not in ["across","any","dealer"]: return "吃牌方位需为 across、any 或 dealer"
			"name","bonus_name":
				if not Catalog.valid_text(e[key],6): return "名称需为 1～6 个字符"
			"cost":
				if not _counter_values(e.cost): return "消耗需为名称到正整数的映射"
			"distinct":
				if not e.distinct is String: return "去重字段需为字符串"
				if e.distinct == "item_card" and e.on == "on_item": continue
				if e.distinct == "source" and e.on in SOURCE_EVENTS: continue
				if e.distinct in ["tile","rank","suit"] and e.on in TILE_EVENTS: continue
				if e.distinct == "meld_kind" and e.on in ["on_meld","on_kong","on_other_meld"]: continue
				return "去重字段与触发时机不匹配"
			"count":
				var maximum: int = {"reforge":7,"reorder":5,"final_exchange":20,"give_pairs":6,"give_set":4,
					"prepare":4,"choose_tail":5,"risk":14}.get(e.action,13)
				if not integer(e.count,1,maximum): return "count 需为 1～%d" % maximum
			"numbers","honors":
				if not integer(e[key],0,5): return "换牌数量无效"
			"animation":
				if not e.animation is String or e.animation != "rise": return "未知动画"
			"scope":
				if e.scope not in ["round","match"]: return "scope 应为 round 或 match"
			"draw","draws","cooldown","every","limit","max":
				if not integer(e[key],0 if key=="cooldown" else 1,1000 if key == "max" else 100): return key+" 超出范围"
			"per_tile","lock","same_suit","drawn_only","unique_target","take_first","replay":
				if not e[key] is bool: return key+" 需要布尔值"
			"value":
				if e.action=="add_counter" and e.value is String and e.value=="higher_scores": continue
				if e.value is String and e.value == "rank" and e.on == "on_chow":
					continue
				if e.action == "multiply_fan":
					if not integer(e.value,2,4): return "倍率需为 2～4"
				elif not integer(e.value,1,100):
					return "value 需为 1～100 的整数"
	if e.action == "exchange" and (e.numbers+e.honors < 1 or e.numbers+e.honors > 5):
		return "换牌区共 1～5 张"
	if e.action == "give_pairs":
		if e.get("pattern") == "same_rank" and e.count != 3:
			return "跨门同点须给三对"
		if e.get("pattern") == "consecutive" and (e.count>4 or e.has("if")):
			return "自选花色连对须无条件，最多四对"
	if e.action == "risk" and ((e.mode=="probe")!=e.has("count") or (e.mode!="reveal" and e.has("limit"))):
		return "仅逐张查验须填 count，仅全部提示可设置横放上限"
	if e.action == "technique":
		if (e.kind in ["show_chow","guard_face"]) != e.has("draws"):
			return "只有亮搭和预留保护必须指定主动摸牌次数"
		if (e.kind in ["show_chow","predict_wait","predict_suit"]) != e.has("value") or (e.has("bonus_name") and not e.has("value")):
			return "只有亮搭、押听张和猜花色需要指定加番，可另填奖励名称"
	if e.action == "item":
		if (e.kind=="choice") != e.has("modes") or (e.kind!="choice" and (e.has("drawn_only") or e.has("unique_target"))):
			return "可选操作只用于 choice 道具且须指定 modes"
		if e.has("warning") and e.kind!="choice": return "使用提示仅支持 choice 道具"
		if e.has("replay") and (e.kind!="choice" or e.modes.size()!=1 or not e.has("limit") or e.has("mode_cost") or e.has("mode_if") or e.has("unique_target") or e.has("drawn_only")):
			return "复用道具应限次并只提供一种不带独立费用或限制的基础操作"
		if e.cooldown==0 and (not e.has("limit") or e.kind!="choice" or not e.modes.all(func(m): return m in ["added","concealed"])):
			return "仅限次且只用于开杠的道具可免弃牌冷却"
		for mode in e.get("modes",[]):
			if mode=="roll_suit" and e.get("unique_target",false): return "随机换类不能按结果去重"
			if (e.get("drawn_only",false) or e.get("unique_target",false)) and Item.MODES[mode][2]!=1:
				return "限定新摸牌或目标去重只适用于单牌操作"
	if e.action == "prepare":
		if e.has("count") and e.kind!="resuit": return "只有换门可以指定张数"
		if e.has("repeat") and (e.kind!="choose" or e.on!="after_deal"): return "仅起手指定普通牌支持连续调整"
		if e.on!="on_pung" and (e.has("every") or e.has("limit")): return "仅碰牌后调整可设置间隔和次数"
	if e.get("per_tile",false) and e.on not in ["on_discard","on_other_discard","after_draw"]:
		return "per_tile 仅用于出牌或摸牌"
	if e.on == "on_round_end" and e.action in ["add_bonus","add_counter"] and e.get("scope") != "match":
		return "局末累计需指定 scope 为 match"
	return _condition(e.on,e.get("if",{}))

static func compile_rules(effects: Variant) -> Dictionary:
	if not effects is Array or effects.is_empty() or effects.size() > 12:
		return {"error":"每张卡需有 1～12 条效果"}
	var hooks := {}
	var traits := {}
	var slots := 0
	var locks := 0
	var jokers := 0
	var counters := {}
	var references := []
	var tags := []
	var conflicts := []
	for index in effects.size():
		var error := _validate(effects[index])
		if not error.is_empty():
			return {"error":"效果 %d：%s" % [index+1,error]}
		var effect: Dictionary = effects[index].duplicate(true)
		var action: String = effect.action
		for key in effect:
			if effect[key] is float:
				effect[key] = int(effect[key])
		effect.index = index
		if not hooks.has(effect.on):
			hooks[effect.on] = []
		hooks[effect.on].append(effect)
		if traits.has(action) and action not in ["add_bonus","add_counter","add_fan","give_tiles","give_set","suit_fan","counter_fan","prepare","clear_counter","reduce_wait"]:
			return {"error":"重复能力 "+action}
		if action=="reduce_wait" and hooks[effect.on].filter(func(h): return h.action=="reduce_wait" and h.target==effect.target).size()>1:
			return {"error":"同一冷却目标只能设置一次"}
		if action == "prepare" and hooks[effect.on].filter(func(h): return h.action=="prepare").size()>4:
			return {"error":"起手调整最多四种选择"}
		for condition in ["counter_gte","counter_lt"]:
			references.append_array(effect.get("if",{}).get(condition,{}).keys())
		if action in ["item","prepare"]:
			references.append_array(effect.get("cost",{}).keys())
			for costs in effect.get("mode_cost",{}).values():
				references.append_array(costs.keys())
			for conditions in effect.get("mode_if",{}).values():
				for predicate in ["counter_gte","counter_lt"]:
					references.append_array(conditions.get(predicate,{}).keys())
		elif action in ["counter_fan","clear_counter","inspect"]:
			references.append(effect.name)
		elif action == "add_counter":
			var scope: String = effect.get("scope","round")
			if counters.get(effect.name,scope) != scope:
				return {"error":"同名计数需使用相同的 scope"}
			counters[effect.name] = scope
		if effect.on == "on_win" and DIVISION_KEYS.any(func(k): return effect.get("if",{}).has(k)):
			tags.append("score_divisions")
		traits[action] = effect
		if action in UNIQUE:
			tags.append(action)
			conflicts.append(action)
		if effect.on in ["on_chow","on_pung"] or action == "chow_from" or (action=="technique" and effect.kind=="show_chow"):
			tags.append("needs_claim")
		match action:
			"pick":
				if effect.mode=="suit":
					tags.append("pick_suit")
					slots += effect.get("ranks",[]).size()
			"preserve_suits":
				conflicts.append_array(["replace0","replace1","replace2"])
			"winning_draw":
				conflicts.append("final_exchange")
			"item":
				if effect.get("modes",[]) == ["added"]:
					tags.append("needs_claim")
			"collect_lines":
				effect.lines = effect.lines.map(func(line): return Array(PackedInt32Array(line)))
			"self_draw_only":
				if effect.get("if",{}).is_empty(): conflicts.append("needs_claim")
			"pass_lock":
				conflicts.append_array(["double_draw","self_draw_only","winning_draw","final_exchange"])
			"deny_win":
				if effect.get("if",{}).has("passed_draw_gte"):
					conflicts.append("final_exchange")
			"give_tiles":
				slots += effect.tiles.size()
				jokers += effect.tiles.count("wildcard")
			"give_pairs":
				slots += 2*effect.count
				if effect.get("pattern")=="same_rank":
					conflicts.append_array(["replace0","replace1","replace2"])
				if effect.get("pattern")=="consecutive":
					tags.append("pick_suit")
					conflicts.append("pick_suit")
			"give_set","give_suit":
				slots += effect.count
				if effect.get("lock",false):
					locks += effect.count
					tags.append("lock%d" % effect.suit)
			"carry":
				slots += 5
			"replace_suit":
				conflicts.append("lock%d" % effect.suit)
				tags.append("replace%d" % effect.suit)
				conflicts.append("replace%d" % effect.suit)
	for e in effects:
		var condition: Dictionary = e.get("if",{})
		if (condition.has("accepted") or e.get("mode_if",{}).values().any(func(c): return c.has("accepted"))) and not traits.has("pledge"):
			return {"error":"判断立约结果需提供 pledge"}
		if (condition.has("chosen_flush") or condition.has("chosen_suit") or "to_suit" in e.get("modes",[])) and traits.get("pick",{}).get("mode")!="suit":
			return {"error":"判断已选花色须先提供选门能力"}
		if condition.has("chosen_flower") and traits.get("pick",{}).get("mode")!="season":
			return {"error":"判断已选花牌须先提供选季能力"}
	var item: Dictionary = traits.get("item",{})
	if "probed_resuit" in item.get("modes",[]) and not traits.has("inspect"):
		return {"error":"查险换门需有付费查牌能力"}
	if traits.has("reduce_wait") and (item.is_empty() or item.cooldown<=0):
		return {"error":"减冷却需要本卡有冷却道具"}
	if traits.has("preserve_suits") and traits.has("replace_suit"):
		return {"error":"保留三门与置换花色冲突"}
	if traits.has("pick") and traits.get("give_pairs",{}).get("pattern")=="consecutive":
		return {"error":"每张卡只可设置一种发牌前选择"}
	for name in references:
		if not counters.has(name):
			return {"error":"缺少 add_counter 定义："+name}
	for e in hooks.get("on_round_end",[]):
		if e.action == "clear_counter" and counters[e.name] != "match":
			return {"error":"局末清空需使用整场计数"}
	if counters.size() > 3:
		return {"error":"每张卡最多使用三个计数"}
	if slots > 13 or locks > 10 or (conflicts.has("needs_claim") and tags.has("needs_claim")):
		return {"error":"起手位、锁牌数量或应牌条件冲突"}
	if jokers > MAX_GIFT_JOKERS:
		return {"error":"起手最多指定两张癞子"}
	if traits.has("replace_suit") and tags.has("lock%d" % traits.replace_suit.suit):
		return {"error":"不能置换锁定的花色"}
	if traits.has("exchange") and (traits.has("reforge") or traits.has("final_exchange")):
		return {"error":"一张卡不能同时占用两种换牌区交互"}
	if traits.has("pass_lock") and ["double_draw","self_draw_only","winning_draw","final_exchange"].any(func(x): return traits.has(x)):
		return {"error":"过胡锁手与双摸、禁止应牌、定向摸牌或停摸冲突"}
	if draw_conflict(traits,traits):
		return {"error":"指定摸入与强制类别摸牌或最终换牌时段冲突"}
	if traits.has("winning_draw") and traits.has("final_exchange"):
		return {"error":"定向摸牌与最终换牌冲突"}
	if traits.has("replace_suit") and traits.get("give_pairs",{}).get("pattern")=="same_rank":
		return {"error":"跨门同点不能同时置换花色"}
	if traits.has("clear_bonus") and not effects.any(func(e): return e.action=="add_bonus" and e.get("scope")=="match"):
		return {"error":"清空累计番数需定义整场 add_bonus"}
	return {"hooks":hooks,"traits":traits,"slots":slots,"locks":locks,"jokers":jokers,
		"tags":tags,"conflicts":conflicts,"counters":counters}
