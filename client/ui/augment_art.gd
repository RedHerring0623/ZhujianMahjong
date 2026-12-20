extends RefCounted

const Cards = preload("res://game/augments.gd")
# Controls own visible art. Keep only a draft's worth of recent icons alive
# between transient draws, rather than retaining every sheet ever visited.
const RECENT_ICONS := 3
static var _textures := {}

static func sheet_path(number: int) -> String:
	return "res://assets/ink/cards%d.webp"%Cards.Catalog.ink_sheet(number)

# All card surfaces, including the small hover image, use the same art source.
static func ink(number: int) -> AtlasTexture:
	var sheet := Cards.Catalog.ink_sheet(number)
	var result := AtlasTexture.new()
	result.atlas = load(sheet_path(number))
	var columns := 1 if sheet==15 else 2
	var rows := 2 if sheet<=15 else 3
	var cell := result.atlas.get_size()/Vector2(columns,rows)
	var slot := (number-1)%4 if sheet<=15 else (number-59)%6
	result.region = Rect2(Vector2(slot%columns,slot/columns)*cell,cell).grow(-6)
	result.filter_clip = true
	return result

static func icon(id: int) -> Texture2D:
	var source: String = Cards.CARDS[id].icon
	var texture: Texture2D = _textures.get(source)
	if texture:
		_textures.erase(source)
	else:
		if Cards.Catalog.valid_ink(source):
			texture = ink(int(source.trim_prefix("ink:")))
		elif Cards.CARDS[id].has("image"):
			var image: Image = Cards.CARDS[id].image
			if not image.has_mipmaps():
				image.generate_mipmaps()
			texture = ImageTexture.create_from_image(image)
		else:
			var path := Cards.Catalog.CUSTOM + source
			if ResourceLoader.exists(path):
				texture = load(path)
		if texture == null:
			push_warning("找不到海克斯插画：" + source)
			texture = ink(1)
		if _textures.size()>=RECENT_ICONS:
			_textures.erase(_textures.keys()[0])
	_textures[source] = texture
	return texture

static func paint(canvas: CanvasItem, texture: Texture2D, area: Rect2, margin := 0.0) -> void:
	var extent := texture.get_size()
	var fitted := area.size * minf(extent.x/area.size.x,extent.y/area.size.y)
	fitted *= maxf(0.8,1.0-margin/220.0)
	canvas.draw_texture_rect_region(texture,area,Rect2((extent-fitted)/2,fitted))
