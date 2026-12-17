extends RefCounted

# The same target definitions drive the referee, the item bar and bot requests.
# Empty labels indicate a single hand selection, except copy which needs two.
const TARGETS := {
	"wildcard":[], "copy":[], "suit":["万","筒","条","字"],
	"shift":["减一","加一"], "resuit":["万","筒","条"], "echo":[], "choice":[]
}
# Each mode is a bounded selection over the player's own hand. The last two
# numbers describe the smallest and largest number of source tiles.
const MODES := {
	"shift":["加减一点",1,1], "swap":["交换点数",2,2], "balance":["分配点数",2,3],
	"echo":["自己末张",1,1], "river_ends":["四家末张",1,1], "river":["借牌河",1,1],
	"resuit":["换门",1,1], "within":["同类换牌",1,1],
	"make_pair":["单张配对",1,1], "make_pung":["对子成刻",1,1], "copy":["复制手牌",1,1],
	"orphan":["补幺九字",1,1], "wind_dragon":["风变三元",1,1], "wind":["指定风牌",1,1],
	"to_suit":["换入选门",1,1], "river_next":["下家牌河",1,1], "river_across":["对家牌河",1,1],
	"river_prev":["上家牌河",1,1], "probed_resuit":["险牌换门",1,1], "roll_suit":["随机换类",1,1],
	"added":["补杠",1,1], "concealed":["暗杠",1,1],
	"choose":["指定牌面",1,1], "sequence":["凑顺子",3,3], "wildcard":["变癞子",1,1]
}

static func last(river: Array) -> int:
	return -1 if river.is_empty() else int(river.back())

static func source_error(kind: String, face: int, wildcard: int, latest: int) -> String:
	if kind != "suit" and face == wildcard:
		return "请选择非癞子手牌"
	if kind in ["shift","resuit"] and face >= 27:
		return "请选择一张数牌"
	if kind == "echo" and (latest < 0 or latest == wildcard or latest == face):
		return "请选择与牌河末张不同的牌"
	return ""

# A deterministic conversion may not produce a wildcard or silently do nothing.
static func transform(kind: String, face: int, target: int, wildcard: int, latest := -1) -> int:
	if not source_error(kind,face,wildcard,latest).is_empty():
		return -1
	var result := -1
	match kind:
		"shift":
			if target not in [0,1]:
				return -1
			result = face + (-1 if target==0 else 1)
			if result < 0 or result/9 != face/9:
				return -1
		"resuit":
			if target not in [0,1,2]:
				return -1
			result = target*9+face%9
		"echo":
			if target != -1: return -1
			result = latest
	return -1 if result == face or result == wildcard else result

static func bot(kind: String, card: int, hand: Array, source: int, wildcard: int, river: Array) -> Dictionary:
	if kind == "choice":
		return {} # Needs the full private decision context, including legal melds.
	var first: int = hand[source]
	var latest := last(river)
	if first == wildcard or not source_error(kind,first,wildcard,latest).is_empty():
		return {}
	var cmd := {"op":"item","card":card,"value":source}
	if kind in ["wildcard","echo"]:
		return cmd
	if kind in ["copy","suit"]:
		for target in hand.size():
			if hand[target] != first and hand[target] != wildcard:
				cmd.extra = target if kind == "copy" else int(hand[target])/9
				return cmd
		return {}
	var best := -1
	for target in TARGETS[kind].size():
		var result := transform(kind,first,target,wildcard)
		if result >= 0 and hand.count(result) > best:
			cmd.extra = target
			best = hand.count(result)
	return cmd if best >= 0 else {}
