extends RefCounted

# Permanent seat IDs in saves and on the wire. Zero denotes a normal game.
# Keep art out of the referee so Linux can load the roster without UI assets.
const Spec = preload("res://game/augments/spec.gd")
const FIRST_PICK := 2
const ROSTER := {
	1: {
		"name":"沈青绫","trade":"织锦师","portrait":"weaver","color":"28756c",
		"style":{"value":1.35,"speed":0.92,"defense":1.0,"open":-3.0},
		"quote":"五万我出了。你那张五筒，借我配个色。",
		"active":"出牌前，将一张数牌改成同门已点亮的牌。",
		"passive":"引线","effect":"你的河尾与对手弃牌同点异门，点亮第三门同点牌。",
		"example":"你打过五万，对手河里有五筒。把九条织成五条，补齐四五六条。",
		"sample":[4,13,26,22],"hint":"织补能凑齐第三门，留意三色三同顺的加番","prefer":{"action":"preserve_suits"},
	},
	2: {
		"name":"唐小满","trade":"龙舟鼓手","portrait":"drummer","color":"a83c2b",
		"style":{"value":0.85,"speed":1.18,"defense":0.85,"open":9.0},
		"quote":"三、四！谁来接这一拍？",
		"active":"出牌亮一搭，第二次主动摸牌前，可用它吃任意一家。",
		"passive":"夺标","effect":"用亮出的搭子吃成顺子，本局胡牌加 4 番。",
		"example":"打出西风，亮三四筒。谁打二筒或五筒都能吃，碰、杠、胡仍优先。",
		"sample":[11,12,10,13],"hint":"吃牌时能积累奖励的牌更合拍","prefer":{"on":"on_chow"},
	},
	3: {
		"name":"陆听雨","trade":"伞匠","portrait":"umbrella","color":"3e5c82",
		"style":{"value":1.0,"speed":1.0,"defense":1.45,"open":0.0},
		"quote":"要等雨落下来才扎伞骨，可就迟了。",
		"active":"出牌时，给剩余手牌中的一种牌面挂伞。",
		"passive":"避雨","effect":"下次主动摸牌起，首次打出它不能被胡，仍可吃碰杠。",
		"example":"打西风时给五筒挂伞。下巡摸牌后再打五筒，这一张就不会放铳。",
		"sample":[29,13,13],"hint":"配合查险，给下一巡留条退路","prefer":{"action":"risk"},
	},
	4: {
		"name":"白砚生","trade":"说书人","portrait":"storyteller","color":"685077",
		"style":{"value":1.12,"speed":1.05,"defense":1.06,"open":-7.0},
		"quote":"五筒，八筒。您猜我等的是哪一张？",
		"active":"报听时亮一真一假两种同类牌，只有你知道真假。",
		"passive":"揭底","effect":"保持这次报听，胡中真牌加 8 番。其他听张照常能胡。",
		"example":"手里四六筒等五筒，配一张不能胡的八筒。用癞子替代五筒不加番。",
		"sample":[12,14,13,16],"hint":"报听加番可与揭底同时生效","prefer":{"condition":"listening"},
	},
	5: {
		"name":"朝仓澪","trade":"风铃匠","portrait":"chime","color":"425986",
		"style":{"value":1.12,"speed":0.98,"defense":1.16,"open":-2.0},
		"quote":"听得见风铃声吗？……再靠近我一点。",
		"active":"打出非癞子数牌，选一位对手，记下这门花色。",
		"passive":"回响","effect":"对方下次出牌同门，本局胡牌加 6 番。双出看首张。",
		"example":"对家连打三筒、四筒。打五筒给对家系铃，若下一张是九筒，铃就响了。",
		"sample":[11,12,13,17],"hint":"观察对手的牌河，用同一门的闲牌兼顾出牌奖励","prefer":{"action":"collect_lines"},
	}
}
const RULES := {
	1: {"kind":"river_complement","name":"织补"},
	2: {"kind":"show_chow","name":"领拍","draws":2,"value":4,"bonus_name":"夺标"},
	3: {"kind":"guard_face","name":"挂伞","draws":1},
	4: {"kind":"predict_wait","name":"卖关子","value":8,"bonus_name":"揭底"},
	5: {"kind":"predict_suit","name":"系铃","value":6,"bonus_name":"回响"}
}
static var profiles := {}

static func _static_init() -> void:
	for id in ROSTER:
		var rule := {"on":"before_discard","action":"technique"}
		rule.merge(RULES[id])
		var spec := Spec.compile_rules([rule])
		if spec.has("error"):
			push_error("角色 %d 的技能无效 · %s" % [id,spec.error])
			continue
		profiles[id] = spec

static func likes(id: int, card: Dictionary) -> bool:
	if not ROSTER.has(id): return false
	var preference: Dictionary = ROSTER[id].prefer
	if preference.has("action"): return card.traits.has(preference.action)
	if preference.has("on"): return card.hooks.has(preference.on)
	for rule in card.hooks.get("on_win",[]):
		if rule.get("if",{}).get(preference.condition,false):
			return true
	return false
