extends RefCounted

enum Id { NONE, DRAGONS, LAST_DANCE, REFORGE, PANDORA }
const NAMES := ["", "大三元！", "最后一舞", "变形重组器", "潘朵拉的备战席"]
const RULES := ["",
	"起手自带中、发、白和本局癞子。四张牌来自牌墙之外，替代四张常规起手牌。",
	"第八次主动摸牌时展开最多二十张。拖一张进手牌，再自由拖换，可自摸。此后跳过主动摸牌，仍可应牌。",
	"起手发牌后，可将最多七张手牌拖入变形区，各自随机变成一张其他的牌。每盘一次。",
	"手牌可拖入备战席，也可拖回。每次主动摸牌前，留在栏内的牌各变一次，照常参与吃碰杠胡。"]
const COLORS := [Color.WHITE, Color("#ffbc85"), Color("#adbeff"), Color("#f3cf7b"), Color("#86e0cc")]
