extends RefCounted

const Art = preload("res://ui/art.gd")
const Ink = preload("res://ui/ink.gd")
const Felt = preload("res://ui/table_felt.gd")
const CALLS := preload("res://assets/ink/calls.png")
const SEALS := {"kong":"明","added":"补","concealed":"暗"}
const GOLD := Color("#ffcf69")
const MINT := Color("#7cead1")
static var halo: GradientTexture2D

static func glow(canvas: CanvasItem, p: Vector2, radius: float, tint: Color) -> void:
	if halo == null:
		halo = GradientTexture2D.new()
		halo.width = 128
		halo.height = 128
		halo.fill = GradientTexture2D.FILL_RADIAL
		halo.fill_from = Vector2(0.5,0.5)
		halo.fill_to = Vector2(1,0.5)
		halo.gradient = Gradient.new()
		halo.gradient.offsets = PackedFloat32Array([0,0.35,1])
		halo.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0.39),Color(1,1,1,0)])
	canvas.draw_texture_rect(halo,Rect2(p-Vector2.ONE*radius,Vector2.ONE*radius*2),false,tint)

# The tile and its brush trail share the exact same path. Derive the tail from
# normalized event time so that skipping frames or replaying HTTP batches is safe.
static func arc(start: Vector2, end: Vector2, t: float, height: float) -> Vector2:
	return start.lerp(end,smoothstep(0,1,t)) - Vector2(0,sin(t*PI)*height)

static func trail(canvas: CanvasItem, start: Vector2, end: Vector2, t: float, height: float, color: Color) -> void:
	var strength := smoothstep(0,0.18,t)*(1-smoothstep(0.76,1.18,t))
	if strength <= 0 or start.distance_squared_to(end) < 1600:
		return
	var normal := (end-start).normalized().orthogonal()
	var path := PackedVector2Array()
	var bloom := PackedColorArray()
	var thread := PackedColorArray()
	var edge := PackedVector2Array()
	const STEPS := 16
	for i in range(STEPS+1):
		var u := float(i)/STEPS
		var time := clampf(t-0.36*(1-u),0,1)
		var p := arc(start,end,time,height)
		var ink := sin(PI*u*0.82) * strength
		path.append(p)
		edge.append(p+normal*(5+8*sin(u*PI+t*4)))
		bloom.append(Color(color,0.15*ink))
		thread.append(Color(color.lerp(Ink.PAPER,0.5*u),0.88*ink))
		if i % 2 == 0:
			var spark := p + normal * (8+16*sin(49*i+7*t))
			Ink.diamond(canvas,spark,1.2+u*1.4,Color(color,ink))
	canvas.draw_polyline_colors(path,bloom,12,true)
	canvas.draw_polyline_colors(path,thread,2.1,true)
	canvas.draw_polyline_colors(edge,thread,1,true)
	glow(canvas,path[-1],58,Color(color,0.5*strength))

static func impact(canvas: CanvasItem, p: Vector2, t: float, color: Color, spread := 1.0) -> void:
	if t < 0 or t >= 1:
		return
	var k := 1.0-(1.0-t)*(1.0-t)
	var fade := 1-smoothstep(0,1,t)
	glow(canvas,p,74*spread,Color(color,0.62*fade))
	canvas.draw_set_transform(p,0,Vector2(spread,0.62))
	for j in range(3):
		var a := k*0.7+TAU*j/3
		canvas.draw_arc(Vector2.ZERO,24+39*k,a,a+1.9,22,Color(color,0.95*fade),2.4-1.3*k,true)
	canvas.draw_set_transform(Vector2.ZERO)
	for i in range(15):
		var d := Vector2.from_angle(i*2.4)*Vector2(spread,0.75)
		var tip := p + d*(19+(44+20*cos(i*17))*k) - Vector2(0,16*sin(t*PI))
		var ink := Color(color.lerp(Ink.PAPER,0.5+0.5*sin(i*37)),fade)
		if i%3 == 0:
			Ink.diamond(canvas,tip,0.8+2.0*fade,ink)
		else:
			canvas.draw_line(tip,tip+d*(7-6*t),ink,1.5,true)

static func lettering(canvas: CanvasItem, kind: String, center: Vector2, side: float, opacity: float) -> void:
	var cell: int = {"chow":0,"pung":1,"win":3}.get(kind,2)
	var size := CALLS.get_size()
	var origin := Vector2(0.48*(cell%2),0.5*(cell/2))
	var source := Rect2(size*origin,size*Vector2(0.48 if cell%2 == 0 else 0.52,0.5))
	var area := Rect2(center-Vector2.ONE*side/2,Vector2.ONE*side)
	canvas.draw_texture_rect_region(CALLS,area,source,Color(1,1,1,opacity))

static func call_meld(canvas: CanvasItem, font: Font, kind: String, seat: int, t: float) -> void:
	var alpha := smoothstep(0,0.09,t)*(1-smoothstep(0.57,0.83,t))
	if alpha <= 0:
		return
	var color := MINT if kind == "chow" else GOLD
	var center := Felt.CENTER
	var angle: float = Felt.DIRECTIONS[seat].angle()
	var radius := 66.0+11*smoothstep(0,0.53,t)
	var scale_factor := 1.0+0.38*(1-smoothstep(0,0.19,t))+0.04*sin(13*t)
	canvas.draw_circle(center,80,Color(Ink.SHADE,alpha),true,-1,true)
	canvas.draw_arc(center,75,0,TAU,100,Color(Ink.GOLD,0.5*alpha),1.5,true)
	canvas.draw_arc(center,radius,angle-0.87,angle+0.87,48,Color(color,alpha),3.0,true)
	Ink.diamond(canvas,center+Felt.DIRECTIONS[seat]*radius,6.0,Color(Ink.PAPER,alpha))
	glow(canvas,center,74,Color(color,0.28*alpha))
	for i in range(24):
		var a := i*2.4+t*0.64
		var distance := 54+(14+24*sin(23*i))*smoothstep(0,0.6,t)
		Ink.diamond(canvas,center+Vector2.from_angle(a)*distance,1.7+sin(47*i),Color(color,alpha))
	lettering(canvas,kind,center,113*scale_factor,alpha)
	if SEALS.has(kind):
		var seal := Rect2(center+Vector2(35,-54),Vector2(27,30))
		Art.box(canvas,seal,Color(Ink.CINNABAR,alpha),3,Color(Ink.GOLD,alpha))
		Art.centered(canvas,font,seal,SEALS[kind],18,Color(Ink.PAPER,alpha))
