extends RefCounted

const TIME := 2.25
const DIRECTORY := "res://assets/settlement/shorts/"
const TITLES := {
	"四暗刻":{"value":64,"file":"teacups"},
	"一色双龙会":{"value":64,"file":"twins"},
	"字一色":{"value":64,"file":"seal"},
	"清幺九":{"value":64,"file":"passes"},
	"小四喜":{"value":64,"file":"banners"},
	"小三元":{"value":64,"file":"lanterns"},
	"一色四同顺":{"value":48,"file":"fans"},
	"一色四节高":{"value":48,"file":"grove"},
}

static func titles_for(value: int) -> Array:
	return TITLES.keys().filter(func(title): return TITLES[title].value == value)

# Keep the paintings available even on installations without the optional films.
static func stream(title: String) -> VideoStream:
	if not TITLES.has(title):
		return null
	var path := DIRECTORY + str(TITLES[title].file) + ".ogv"
	return load(path) as VideoStream if ResourceLoader.exists(path) else null

static func poster(title: String) -> Texture2D:
	return load(DIRECTORY + str(TITLES[title].file) + ".webp")
