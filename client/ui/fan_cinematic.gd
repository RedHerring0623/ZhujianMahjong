extends Node2D

const Ink = preload("res://ui/ink.gd")
const Art = preload("res://ui/art.gd")
const Guide = preload("res://game/fan_guide.gd")
const Shorts = preload("res://ui/short_film.gd")
const Phone = preload("res://ui/phone.gd")
const FRAME := Rect2(108,409,544,340)
const PAINT = preload("res://ui/fan_painting.gdshader")
const SHEETS := ["winds","ink","stars","moon","jade"]
# Each entry owns a painting and a motion score. Order matches the 3 × 3 art sheets.
enum Path { COMPASS, SPIRAL, LEAVES, LAMPS, PILLARS, PAIRS, ORBIT, PEAKS, WAVES, STARS, BLOOM, CUT, FALL, RIPPLE }
const SCENES := {
	"大四喜":[0, Path.COMPASS, 4], "大三元":[1, Path.SPIRAL, 3], "绿一色":[2, Path.LEAVES, 16],
	"九莲宝灯":[3, Path.LAMPS, 9], "四杠":[4, Path.PILLARS, 4], "连七对":[5, Path.PAIRS, 14],
	"十三幺":[6, Path.ORBIT, 13], "清幺九":[7, Path.PEAKS, 2], "小四喜":[8, Path.COMPASS, 3],
	"小三元":[9, Path.SPIRAL, 2], "字一色":[10, Path.PILLARS, 7], "四暗刻":[11, Path.FALL, 4],
	"一色双龙会":[12, Path.ORBIT, 2], "一色四同顺":[13, Path.WAVES, 4], "一色四节高":[14, Path.PEAKS, 4],
	"一色四步高":[15, Path.FALL, 8], "三杠":[16, Path.PILLARS, 3], "混幺九":[17, Path.ORBIT, 8],
	"七对":[36, Path.PAIRS, 14],
	"七星不靠":[18, Path.STARS, 7], "全双刻":[19, Path.RIPPLE, 4], "清一色":[20, Path.WAVES, 1],
	"一色三同顺":[21, Path.WAVES, 3], "一色三节高":[22, Path.PEAKS, 3],
	"全大":[23, Path.PEAKS, 7], "全中":[24, Path.RIPPLE, 3], "全小":[25, Path.LEAVES, 3],
	"清龙":[26, Path.SPIRAL, 1], "三色双龙会":[37, Path.ORBIT, 3],
	"全不靠":[27, Path.STARS, 14], "组合龙":[28, Path.WAVES, 9], "花龙":[29, Path.SPIRAL, 7],
	"妙手回春":[30, Path.LEAVES, 9], "海底捞月":[31, Path.RIPPLE, 6], "杠上开花":[32, Path.BLOOM, 12],
	"抢杠和":[33, Path.CUT, 2], "和绝张":[34, Path.LAMPS, 1], "无番和":[35, Path.BLOOM, 9],
	"一色三步高":[38, Path.FALL, 3], "全带五":[39, Path.BLOOM, 5], "三同刻":[40, Path.PILLARS, 3],
	"三暗刻":[41, Path.FALL, 3], "大于五":[42, Path.LEAVES, 5], "小于五":[43, Path.LAMPS, 3],
	"三风刻":[44, Path.COMPASS, 3],
}

const CENTER := Vector2(479,550)
# Landmarks in the original square paintings, in 418 × 418 reference coordinates.
const STARS := [Vector2(61,53), Vector2(127,65), Vector2(164,104), Vector2(213,138),
	Vector2(285,150), Vector2(351,139), Vector2(309,88)]
const LOTUSES := [Vector2(107,135),Vector2(211,113),Vector2(323,135),Vector2(86,219),
	Vector2(213,198),Vector2(341,216),Vector2(127,308),Vector2(302,308),Vector2(210,351)]
const ORPHANS := [0,8,9,17,18,26,27,28,29,30,31,32,33]
var font: Font
var brush: Font
var key := ""
var amount := 0
var progress := 0.0
var painting := ColorRect.new()
var paint := ShaderMaterial.new()
var sheet := -1
var sparks := Node2D.new()
var inscription := Node2D.new()
var player: VideoStreamPlayer

func _ready() -> void:
	painting.mouse_filter = Control.MOUSE_FILTER_IGNORE
	painting.size = Vector2(448,408)
	painting.position = CENTER - painting.size/2
	paint.shader = PAINT
	painting.material = paint
	add_child(painting)
	add_child(sparks)
	sparks.position = CENTER
	sparks.draw.connect(_draw_sparks)
	add_child(inscription)
	inscription.draw.connect(_draw_inscription)
	visibility_changed.connect(_sync_film)

func _sync_film() -> void:
	if player == null or player.stream == null:
		return
	if not visible:
		_stop_film()
	else:
		player.paused = not is_visible_in_tree()

func _stop_film() -> void:
	if player:
		player.stop()
		player.stream = null
		player.hide()
	painting.show()
	sparks.show()
	queue_redraw()

func _start_film() -> void:
	_stop_film()
	if not Shorts.TITLES.has(key) or DisplayServer.get_name() == "headless":
		return
	var film := Shorts.stream(key)
	if film == null:
		return
	if player == null:
		player = VideoStreamPlayer.new()
		player.expand = true
		player.position = FRAME.position
		player.size = FRAME.size
		player.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(player)
	player.stream = film
	player.paused = false
	player.play()
	player.show()
	painting.hide()
	sparks.hide()

func play_at(name_text: String, fan: int, t: float) -> void:
	var scene: Array = SCENES[name_text]
	var index: int = scene[0]
	if key != name_text or not visible:
		key = name_text
		amount = fan
		paint.set_shader_parameter("cell",Vector2(index % 3, (index % 9) / 3))
		paint.set_shader_parameter("drift",Vector2.from_angle(index * 2.4) * 0.035)
		inscription.queue_redraw()
		_start_film()
	progress = clampf(t,0,1)
	if player and player.stream != null and (not player.is_playing() or (progress > 0.22 and player.stream_position <= 0)):
		_stop_film()
	# A working film doesn't need its fallback atlas. Load it only when the
	# painting is actually visible, including a decoder failure mid-playback.
	if painting.visible:
		if sheet != index / 9:
			sheet = index / 9
			paint.set_shader_parameter("paintings",load("res://assets/settlement/%s.webp"%SHEETS[sheet]))
		paint.set_shader_parameter("progress",progress)
	inscription.position = Vector2(736 + 65*(1-smoothstep(0.08,0.32,progress)), 510)
	inscription.modulate.a = smoothstep(0.08,0.34,progress)
	if sparks.visible:
		sparks.queue_redraw()
	modulate.a = smoothstep(0,0.11,progress) * (1-smoothstep(0.82,1.0,progress))
	show()

func _draw() -> void:
	if player and player.visible:
		Ink.panel(self,Rect2(80,386,1280,386),Ink.INK,Ink.LINE)
		Ink.panel(self,FRAME.grow(7),Ink.SHADE,Ink.GOLD)
	else:
		draw_rect(Rect2(0,337,1440,426),Ink.SHADE)
		Ink.panel(self,Rect2(43,338,1354,424),Ink.INK,Ink.LINE)

func _draw_inscription() -> void:
	Art.label(inscription,brush,Vector2(0,69),key,69,Color("#fff0ce"))
	inscription.draw_line(Vector2(3,93),Vector2(398,93),Color("#8a744b"),1,true)
	inscription.draw_multiline_string(font,Vector2(4,137),Guide.NOTES[key],HORIZONTAL_ALIGNMENT_LEFT,598,26 if Phone.active else 22,3,Art.IVORY,Art.WRAP)
	Art.label(inscription,font,Vector2(5,-18),"%d 番" % amount,32,Art.GOLD)

func _draw_sparks() -> void:
	if key == "九莲宝灯" or key == "七星不靠":
		_draw_lights()
		return
	if key == "十三幺":
		_draw_orphans()
	var scene: Array = SCENES[key]
	var path: Path = scene[1]
	var count: int = scene[2]
	var t := progress
	for i in range(count):
		var u := (i + 0.5)/count
		var phase := clampf((t-0.09-u*0.18)/0.63,0,1)
		var v := smoothstep(0,1,phase)
		var angle := TAU*u
		var radial := Vector2.from_angle(angle)
		var pos := Vector2.ZERO
		var tail := Vector2.ZERO
		var color := Color("#ffdd91",sin(PI*phase)*0.88)
		match path:
			Path.COMPASS:
				radial = Vector2.UP.rotated(TAU*i/count)
				pos = radial * lerpf(167,84,v)
				tail = radial * 28
			Path.SPIRAL:
				pos = Vector2.from_angle(angle + v*3.3) * Vector2(161,112) * (1-v*0.50)
				tail = Vector2.from_angle(angle + v*3.3 - 0.45) * Vector2(161,112) * (1-v*0.50) - pos
			Path.LEAVES:
				pos = Vector2(lerpf(-177,174,v)+sin(angle)*47,cos(angle+v*4)*97 - v*38)
				Art.leaf(sparks,pos,Vector2(18,-6).rotated(angle+v),color)
			Path.LAMPS:
				pos = Vector2((u-0.5)*304,99 - v*(105+cos(angle)*38))
				sparks.draw_circle(pos,12,color*Color(1,0.8,0.45,0.23),true,-1,true)
				tail = Vector2(0,10)
			Path.PILLARS, Path.FALL, Path.PEAKS:
				pos.x = (u-0.5)*302
				var top := (1-u)*70 if path == Path.PEAKS else cos(angle)*25
				pos.y = lerpf(126,top-70,v) if path != Path.FALL else lerpf(-126,65-top,v)
				tail = Vector2(-18,20) if path == Path.PEAKS else Vector2(0,38 if path == Path.PILLARS else -37)
			Path.PAIRS:
				var pair := i/2
				var flank := 1 if i%2 == 0 else -1
				pos.x = (pair-3)*43 + flank*lerpf(25,5,v)
				pos.y = flank*(1-v)*93 + (-pair*13+38 if key == "连七对" else sin(pair*1.1)*32)
				tail = Vector2(flank*8,flank*10)
			Path.ORBIT:
				pos = Vector2.from_angle(angle + v*1.9) * Vector2(175,94) * lerpf(1.0,0.70,v)
				tail = pos.orthogonal().normalized()*13
			Path.WAVES:
				pos = Vector2(lerpf(-172,171,v),sin(v*TAU+angle)*48 + (u-0.5)*120)
				tail = Vector2(-26,-cos(v*TAU+angle)*14)
			Path.STARS:
				pos = Vector2(sin(i*2.41)*149,cos(i*3.83)*110)
				sparks.draw_line(pos-Vector2(0,7),pos+Vector2(0,7),color,1,true)
				sparks.draw_line(pos-Vector2(6,0),pos+Vector2(6,0),color,1,true)
			Path.BLOOM:
				pos = radial*lerpf(10,132,v)*Vector2(1,0.78)
				Art.leaf(sparks,pos,radial*21,color)
			Path.CUT:
				pos = Vector2(lerpf(-159,146,v),lerpf(112,-112,v)+i*18)
				tail = Vector2(-53,37)
			Path.RIPPLE:
				var radius := 8+v*78
				pos = Vector2((u-0.5)*204, 78 - sin(angle)*26)
				sparks.draw_set_transform(pos,0,Vector2(1,0.23))
				sparks.draw_arc(Vector2.ZERO,radius,0,TAU,48,color,1.8,true)
				sparks.draw_set_transform(Vector2.ZERO)
		if tail != Vector2.ZERO:
			sparks.draw_line(pos+tail,pos,color,1.6,true)
		sparks.draw_circle(pos,2.8,color,true,-1,true)

func _landmark(point: Vector2) -> Vector2:
	# Invert the shader's slow camera move so light stays attached to the brushwork.
	var drift := Vector2.from_angle(int(SCENES[key][0])*2.4)*0.035
	return ((point/418 - Vector2(0.5,0.5)) - drift*(progress-0.5)) * painting.size / (0.99-0.07*progress)

func _draw_lights() -> void:
	var stars := key == "七星不靠"
	var points := STARS if stars else LOTUSES
	for i in range(points.size()):
		var delay := 0.11 + i*0.054
		var lit := smoothstep(delay,delay+0.11,progress)
		if lit <= 0:
			continue
		var pos := _landmark(points[i])
		var pulse := 0.76+0.24*sin((progress-delay)*12)
		var color := Color("#ffe39a",lit)
		if stars and i > 0:
			var previous := _landmark(points[i-1])
			sparks.draw_line(previous,previous.lerp(pos,lit),Color(color,lit*0.78),1.7,true)
		for ring in range(4,0,-1):
			sparks.draw_circle(pos,(2.0+ring*3.5)*pulse,Color(color,lit*0.075),true,-1,true)
		if stars:
			sparks.draw_line(pos-Vector2.UP*9*pulse,pos+Vector2.UP*9*pulse,color,1,true)
			sparks.draw_line(pos-Vector2.RIGHT*6*pulse,pos+Vector2.RIGHT*6*pulse,color,1,true)
		else:
			Art.leaf(sparks,pos,Vector2(sin(progress*14+i)*2,-16*lit*pulse),color)
		sparks.draw_circle(pos,2.5,color,true,-1,true)

func _draw_orphans() -> void:
	for i in range(ORPHANS.size()):
		var t := smoothstep(0.09+i*0.028,0.39+i*0.028,progress)
		if t <= 0:
			continue
		var x := (i-6)*25.5
		var pos := Vector2(x,139+absf(x)*0.11).lerp(Vector2(x*1.3,-40),1-t)
		sparks.draw_set_transform(pos, (i-6)*0.025,Vector2(maxf(0.03,t),1))
		Art.face(sparks,Rect2(-12,-17,24,34),ORPHANS[i])
	sparks.draw_set_transform(Vector2.ZERO)
