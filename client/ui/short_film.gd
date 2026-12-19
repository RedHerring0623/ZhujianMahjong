extends RefCounted

const TIME := 2.25
const DIRECTORY := "res://assets/settlement/shorts/"
const TITLES := {
	"四暗刻":"teacups",
	"一色双龙会":"twins",
	"字一色":"seal",
	"清幺九":"passes",
	"小四喜":"banners",
	"小三元":"lanterns",
}

# Keep the paintings available even on installations without the optional films.
static func stream(title: String) -> VideoStream:
	if not TITLES.has(title):
		return null
	var path := DIRECTORY + str(TITLES[title]) + ".ogv"
	return load(path) as VideoStream if ResourceLoader.exists(path) else null

static func poster(title: String) -> Texture2D:
	return load(DIRECTORY + str(TITLES[title]) + ".webp")
