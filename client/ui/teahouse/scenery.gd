extends Node2D

const Ink = preload("res://ui/ink.gd")
const Phone = preload("res://ui/phone.gd")
const SCENES := [
	preload("res://assets/teahouse/gate.webp"),
	preload("res://assets/teahouse/hall.webp"),
	preload("res://assets/teahouse/room.webp"),
]
const LIGHTS := [
	[Vector2(1338,247), Vector2(1203,303), Vector2(1053,376)],
	[Vector2(106,122), Vector2(228,90), Vector2(1328,121)],
	[Vector2(164,70), Vector2(1373,82)],
]
const AVATARS := preload("res://assets/teahouse/avatars.webp")
const PORTRAITS := ["丹鹤","橘猫","玉兔","锦鲤","小熊猫","夜枭","孔雀","白鹿","春燕","白狐","青龙","熊猫"]
const GATE := 0
const HALL := 1
const ROOM := 2
var scene := GATE
var elapsed := 0.0
var light := GradientTexture2D.new()

static func portrait(index: int) -> AtlasTexture:
	var icon := AtlasTexture.new()
	icon.atlas = AVATARS
	index = clampi(index,0,PORTRAITS.size()-1)
	var cell := AVATARS.get_size()/Vector2(4,3)
	icon.region = Rect2(Vector2(index%4,floori(index/4.0))*cell,cell).grow(-4)
	icon.filter_clip = true
	return icon

func _ready() -> void:
	light.gradient = Gradient.new()
	light.gradient.colors = PackedColorArray([Color("#ffeabc"),Color("#ffbb5400")])
	light.fill = GradientTexture2D.FILL_RADIAL
	light.fill_from = Vector2(0.5,0.5)
	light.fill_to = Vector2(1,0.5)

func _process(delta: float) -> void:
	if is_visible_in_tree():
		elapsed += delta
		queue_redraw()

func _draw() -> void:
	var view := Phone.screen if Phone.active else Rect2(Vector2.ZERO,Phone.BASE)
	var canvas := view.merge(Rect2(Vector2.ZERO,Phone.BASE))
	# Keep the painted table centred under the four seats, including on ultrawide phones.
	if scene == ROOM:
		draw_texture_rect(SCENES[scene],canvas,false,Color("#7b8586"))
		canvas = Rect2(Vector2.ZERO,Phone.BASE)
	else:
		var scaled := Phone.BASE*maxf(canvas.size.x/1440,canvas.size.y/900)
		canvas = Rect2(canvas.get_center()-scaled*0.5,scaled)
	draw_texture_rect(SCENES[scene],canvas,false)
	for spot: Vector2 in LIGHTS[scene]:
		var p := canvas.position+canvas.size*spot/Phone.BASE
		var glow := 0.14+0.06*sin(elapsed*1.8+spot.x)
		draw_texture_rect(light,Rect2(p-Vector2(86,86),Vector2(172,172)),false,Color(Color.WHITE,glow))
	if scene == GATE:
		for i in range(22):
			var phase := fposmod(elapsed*(0.06+0.008*(i%5))+0.43*i,1.0)
			var p := Vector2(704+i*281%718+sin(phase*TAU+i)*29,900-510*phase)
			draw_circle(p,1.1+i%2,Color(Ink.GOLD,0.54*sin(PI*phase)),true,-1,true)
