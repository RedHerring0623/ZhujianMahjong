extends Node2D

const Ink = preload("res://ui/ink.gd")
const Phone = preload("res://ui/phone.gd")
const NAMES := {"lake":"竹间湖景","rain":"雨打竹窗","dusk":"晚渡归舟"}
const TABLE := Rect2(36,86,1368,577)
const SETTINGS := "user://table_scenery.cfg"

# The chosen scene is owned by this installation, not by a seat or save slot.
static var selected := "lake"
static var animated := true
static var current: Texture2D
var theme_id := ""
var clock := 0.0
var tick := 0
var preview := Rect2()
var allow_motion := true
var left_clear := true
var right_clear := true
var motion_paused := false
var sample_time := 0.0
var sample_frames := 0
var stable_seconds := 0

static func texture_for(id: String) -> Texture2D:
	if id == "lake" or not NAMES.has(id):
		return Ink.LAKE
	var path := "res://assets/ink/tables/"+id+".webp"
	var asset := load(path) as Texture2D if ResourceLoader.exists(path) else null
	return asset if asset != null else Ink.LAKE

static func restore(path := SETTINGS) -> void:
	var config := ConfigFile.new()
	selected = "lake"
	animated = true
	if FileAccess.file_exists(path) and config.load(path)==OK:
		var choice = config.get_value("table","scene","lake")
		var motion = config.get_value("table","motion",true)
		if choice is String and NAMES.has(choice):
			selected = choice
		if motion is bool:
			animated = motion
	current = texture_for(selected)
	if current == Ink.LAKE:
		selected = "lake"

static func background() -> Texture2D:
	if current == null:
		restore()
	return current

static func save(id: String, motion: bool, path := SETTINGS) -> Error:
	if not NAMES.has(id):
		return ERR_INVALID_PARAMETER
	var texture := texture_for(id)
	if id != "lake" and texture == Ink.LAKE:
		return ERR_FILE_NOT_FOUND
	var config := ConfigFile.new()
	config.set_value("table","scene",id)
	config.set_value("table","motion",motion)
	var error := config.save(path)
	if error==OK:
		selected = id
		animated = motion
		current = texture
	return error

static func bounds() -> Rect2:
	return Rect2(21-Phone.extra,93,1398+Phone.extra*2,534) if Phone.active else TABLE

static func paint(canvas: CanvasItem, texture: Texture2D, area: Rect2) -> void:
	if texture == Ink.LAKE:
		canvas.draw_texture_rect(texture,area,false)
		return
	# Preserve the proportions of the lantern and boat on ultrawide screens.
	# Only the empty middle of the silk stretches between the two banks.
	var src := texture.get_size()
	var edge := roundf(src.x*0.28)
	var side := minf(roundf(area.size.y*edge/src.y),floorf(area.size.x*0.30))
	var left := area.position
	for i in 2:
		var at := left if not i else Vector2(area.end.x-side,left.y)
		var sample := Rect2(0 if not i else src.x-edge,0,edge,src.y)
		var region := Rect2(at,Vector2(side,area.size.y))
		canvas.draw_texture_rect_region(texture,region,sample,Color("#c2d4d5"))
	canvas.draw_texture_rect_region(texture,Rect2(left+Vector2(side,0),area.size-Vector2(2*side,0)),
		Rect2(edge,0,src.x-2*edge,src.y),Color("#c2d4d5"))

func _ready() -> void:
	visibility_changed.connect(_listen)
	background()
	configure(selected,animated)

func configure(id: String, motion: bool) -> void:
	theme_id = id
	allow_motion = motion
	motion_paused = false
	stable_seconds = 0
	_listen()
	queue_redraw()

func reserve_edges(bench: bool, items: bool) -> void:
	# Bench tiles occupy the left eave. Even a collapsed item bar uses the right.
	if left_clear == (not bench) and right_clear == (not items):
		return
	left_clear = not bench
	right_clear = not items
	_listen()
	queue_redraw()

func _listen() -> void:
	sample_time = 0
	sample_frames = 0
	set_process(is_visible_in_tree() and allow_motion and theme_id!="lake" and (left_clear or right_clear))

func _sample_motion(delta: float) -> void:
	# Ignore suspend/resume gaps. Only stop optional effects after a full
	# slow second, then require three steady seconds to avoid flicker.
	if delta<=0 or delta>0.25:
		return
	sample_time += delta
	sample_frames += 1
	if sample_time<1.0:
		return
	var fps := sample_frames/sample_time
	sample_time = 0.0
	sample_frames = 0
	stable_seconds = stable_seconds+1 if motion_paused and fps>=29 else 0
	if not motion_paused and fps<25:
		motion_paused = true
		queue_redraw()
	elif motion_paused and stable_seconds>=3:
		motion_paused = false
		queue_redraw()

func _process(delta: float) -> void:
	if Phone.active and not preview.has_area():
		_sample_motion(delta)
		if motion_paused:
			return
	clock += delta
	# Only the table edge redraws. Leave the tiles, names and compass cached.
	var frame := floori(clock*(18 if Phone.active else 24))
	if frame != tick:
		tick = frame
		queue_redraw()

func _draw() -> void:
	if motion_paused or not allow_motion or theme_id=="lake" or not (left_clear or right_clear):
		return
	var area := preview if preview.has_area() else bounds().grow(-7)
	var h := area.size.y
	var left := area.position
	var right := Vector2(area.end.x,left.y)
	var small := Phone.active and not preview.has_area()
	if theme_id=="rain":
		# Droplets stay inside the two empty strips under the eaves.
		for i in range(9 if small else 21):
			var on_left := i%2==0
			if (on_left and not left_clear) or (not on_left and not right_clear):
				continue
			var base := left if on_left else right
			var offset := 0.237+fmod(i*0.117,0.136)
			var t := fmod(clock*(0.83+i%3*0.14)+i*0.413,1.0)
			var p := base+Vector2(offset if on_left else -offset,0.06+0.316*t*t)*h
			var color := Color("#caeef2",0.44*sin(PI*t))
			draw_line(p-Vector2(-0.4,2+t*10),p,color,1,true)
			draw_circle(p,1.15,color,true,-1,true)
		if small:
			return
		for side in 2:
			var center := Vector2(area.end.x-h*0.237 if side else left.x+h*0.208,area.end.y-11)
			for j in 5:
				var t := clock*2.1+j*2.63+side
				var point := center+Vector2(11*sin(t),j-2)
				var span := Vector2(6+3*cos(t*1.1),0)
				draw_line(point-span,point+span,Color(Ink.GOLD,0.17+0.12*sin(t)),1,true)
	else:
		if right_clear:
			for i in range(6 if small else 12):
				var t := clock*0.72+i*1.64
				var p := right+Vector2(-.289+.047*sin(t),.395+i*.009)*h
				var span := Vector2(5+3*sin(t*1.44),0)
				draw_line(p-span,p+span,Color(Ink.GOLD,0.21+0.17*sin(t*2.4)),1.3,true)
		if left_clear:
			for i in range(2 if small else 5):
				var t := fmod(clock*.12+i*.217,1.0)
				var p := left+Vector2(.037+.205*t,.05+.17*t+.028*sin(t*9+i))*h
				Ink.diamond(self,p,1.8,Color(Ink.PAPER,.54*sin(t*PI)))
