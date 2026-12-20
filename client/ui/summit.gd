extends Node2D

const Art = preload("res://ui/art.gd")
const SCROLL = preload("res://assets/ink/summit.png")
const Phone = preload("res://ui/phone.gd")
var clock := 0.0
var light := GradientTexture2D.new()
var speck := GradientTexture2D.new()
var motes := PackedVector4Array()

func _ready() -> void:
	light.gradient = Gradient.new()
	light.gradient.colors = PackedColorArray([Color("#fff6c3"),Color("#ffcf6b00")])
	light.fill = GradientTexture2D.FILL_RADIAL
	light.fill_from = Vector2(0.5,0.5)
	light.fill_to = Vector2(1,0.5)
	if Phone.active:
		# Keep the soft edges without tessellating dozens of tiny circles per frame.
		speck.width = 32
		speck.height = 32
		speck.gradient = Gradient.new()
		speck.gradient.offsets = PackedFloat32Array([0,0.55,1])
		speck.gradient.colors = PackedColorArray([Color.WHITE,Color.WHITE,Color.TRANSPARENT])
		speck.fill = GradientTexture2D.FILL_RADIAL
		speck.fill_from = light.fill_from
		speck.fill_to = light.fill_to
		motes.resize(56)

func _process(delta: float) -> void:
	if is_visible_in_tree():
		clock += delta
		queue_redraw()

func _draw() -> void:
	if Phone.active:
		var zoom := maxf(Phone.screen.size.x/1440.0,Phone.screen.size.y/900.0)
		var crop := (Phone.screen.size-Phone.BASE*zoom)*Vector2(0.5,0.25)
		draw_set_transform(Phone.screen.position+crop,0,Vector2.ONE*zoom)
	draw_texture_rect(SCROLL,Rect2(0,0,1440,900),false)
	# Warm pinpricks in the windows and motes rising out of the mist.
	for p in [Vector2(1270,512),Vector2(1230,494),Vector2(1158,528),Vector2(1184,460)]:
		var k := 0.21 + 0.08 * sin(clock*2.2+p.x)
		draw_texture_rect(light,Rect2(p-Vector2(42,42),Vector2(84,84)),false,Color(Color.WHITE,k))
	for i in range(56):
		var t := fposmod(clock*(0.052+0.004*(i%9))+i*0.73,1.0)
		var x := 532 + (257*i)%924 + 36*sin(i+TAU*t)
		var p := Vector2(x,1015-810*t)
		var power := sin(t*PI) * (0.66+0.33*sin(i*14+clock*2.4))
		draw_texture_rect(light,Rect2(p-Vector2(12,12),Vector2(24,24)),false,Color(Color.WHITE,power*0.38))
		var radius := 1.4+0.52*sin(i)
		if Phone.active:
			motes[i] = Vector4(p.x,p.y,radius,power)
		else:
			draw_circle(p,radius,Color(1,0.97,0.71,power),true,-1,true)
	# Draw all the mobile cores together so glows and cores form two batches.
	for mote in motes:
		var half_size := Vector2.ONE*mote.z*1.3
		draw_texture_rect(speck,Rect2(Vector2(mote.x,mote.y)-half_size,half_size*2),false,Color(1,0.97,0.71,mote.w))
	# Independent wind trajectories keep the painting and all of the hit regions still.
	for i in range(12):
		var t := fposmod(clock*(0.049+0.0025*(i%6))+i*0.38197,1.0)
		var p := Vector2(1550-780*t-sin(i*13.8)*235, -100+1070*t)
		p += Vector2(sin(i*9.1+t*16)*78,cos(t*18+i)*17)
		var angle := sin(t*18+i*4)*0.97 + t*4.6
		var length := (16+11*(i%3))*(0.66+0.32*cos(i+t*22))
		var v := Vector2.from_angle(angle)*length
		var c := Color("#184643") if i%3 else Color("#c99a49")
		Art.leaf(self,p,v,Color(c,0.74*sin(PI*t)))
		draw_line(p,p+v*0.83,Color(1,0.93,0.57,0.45*sin(PI*t)),0.8,true)
