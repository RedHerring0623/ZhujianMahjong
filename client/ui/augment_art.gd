extends RefCounted

const Cards = preload("res://game/augments.gd")
const ART := [
	preload("res://assets/ink/cards1.webp"),preload("res://assets/ink/cards2.webp"),
	preload("res://assets/ink/cards3.webp"),preload("res://assets/ink/cards4.webp"),
	preload("res://assets/ink/cards5.webp"),preload("res://assets/ink/cards6.webp"),
	preload("res://assets/ink/cards7.webp"),preload("res://assets/ink/cards8.webp"),
	preload("res://assets/ink/cards9.webp"),preload("res://assets/ink/cards10.webp"),
	preload("res://assets/ink/cards11.webp"),preload("res://assets/ink/cards12.webp"),
	preload("res://assets/ink/cards13.webp"),preload("res://assets/ink/cards14.webp"),
	preload("res://assets/ink/cards15.webp"),preload("res://assets/ink/cards16.webp"),
	preload("res://assets/ink/cards17.webp"),preload("res://assets/ink/cards18.webp"),
	preload("res://assets/ink/cards19.webp"),preload("res://assets/ink/cards20.webp"),
	preload("res://assets/ink/cards21.webp"),preload("res://assets/ink/cards22.webp"),
]
static var _textures := {}

# All card surfaces, including the small hover image, use the same art source.
static func ink(number: int) -> AtlasTexture:
	var sheet := Cards.Catalog.ink_sheet(number)
	var result := AtlasTexture.new()
	result.atlas = ART[sheet-1]
	var columns := 1 if sheet==15 else 2
	var rows := 2 if sheet<=15 else 3
	var cell := result.atlas.get_size()/Vector2(columns,rows)
	var slot := (number-1)%4 if sheet<=15 else (number-59)%6
	result.region = Rect2(Vector2(slot%columns,slot/columns)*cell,cell).grow(-6)
	result.filter_clip = true
	return result

static func icon(id: int) -> Texture2D:
	var source: String = Cards.CARDS[id].icon
	if not _textures.has(source):
		var texture: Texture2D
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
		_textures[source] = texture
	return _textures[source]

static func paint(canvas: CanvasItem, texture: Texture2D, area: Rect2, margin := 0.0) -> void:
	var extent := texture.get_size()
	var fitted := area.size * minf(extent.x/area.size.x,extent.y/area.size.y)
	fitted *= maxf(0.8,1.0-margin/220.0)
	canvas.draw_texture_rect_region(texture,area,Rect2((extent-fitted)/2,fitted))
