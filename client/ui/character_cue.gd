extends RefCounted

const Ink = preload("res://ui/ink.gd")
const Art = preload("res://ui/art.gd")
const Layout = preload("res://ui/table_layout.gd")
const Phone = preload("res://ui/phone.gd")
const Portrait = preload("res://ui/character_art.gd")
const Motion = preload("res://ui/portrait_motion.gd")
const PANEL := Rect2(591,305,258,132)

# A busy upper river can reach into the negative space above the compass.
# Measure the visible snapshot, never the next state in the playback queue.
static func picture_rect(event: Dictionary) -> Rect2:
	var frame: Dictionary = event.get("view",{})
	var count := 0
	if frame.has("rivers"):
		count = frame.rivers[posmod(int(frame.seat)+2,4)].size()
	var high := 172.0 if Phone.active else 184.0
	if count > 0:
		var river := Layout.river_slot(2,count-1,count)
		high = minf(high,PANEL.end.y-river.end.y-10)
	if event.faces.size()>1 or event.caption.contains(" · "):
		high = minf(high,148)
	return Rect2(PANEL.position.x+1,PANEL.end.y-high-2,high,high)

static func paint(canvas: CanvasItem, font: Font, brush: Font, event: Dictionary, t: float) -> void:
	var hero: Dictionary = Portrait.Characters.ROSTER[int(event.hero)]
	var tint := Color(hero.color)
	var box := PANEL
	var image := picture_rect(event)
	var rise := 1.0-smoothstep(0,0.27,t)
	box.position.y += 10*rise
	image.position.y += 10*rise
	Ink.panel(canvas,box,Color("#062527fc"),Ink.GOLD)
	var ground := Rect2(box.position+Vector2(2,2),Vector2(image.size.x,box.size.y-4))
	Portrait.wash(canvas,ground,Color(tint.lightened(0.22),0.56),Color(tint,0.05))
	var middle := Vector2(image.get_center().x,box.position.y+61)
	for r in [53,59]:
		canvas.draw_arc(middle,r,0,TAU,56,Color(Ink.GOLD,0.54),1,true)
	for i in 13:
		var a := i*TAU/13+0.28*t
		Ink.diamond(canvas,middle+Vector2.from_angle(a)*56,2,Ink.GOLD)
	# The loom has no pointer to any private tile. The strand stays inside the panel.
	if event.skill=="river_complement":
		for side in [-1,1]:
			var pts := PackedVector2Array()
			for j in 27:
				var u := j/26.0
				pts.append(middle+Vector2((u-0.5)*136,side*30*sin(u*TAU+t*2)))
			canvas.draw_polyline(pts,Ink.JADE if side>0 else Ink.GOLD,1.8,true)
	Motion.paint(canvas,Portrait.pose(event.hero),image,hero.portrait,t,
		event.skill=="predict_wait" and event.faces.size()==1)
	Portrait.wash(canvas,Rect2(ground.position.x,ground.end.y-22,ground.size.x,22),Color(Ink.INK,0),Color(Ink.INK,0.72))
	var count: int = event.faces.size()
	var description: PackedStringArray = event.caption.split(" · ",true,1)
	var full := count>1 or description.size()>1
	var col := Rect2(box.end.x-(110 if full else 91),box.position.y+7,100 if full else 82,116)
	var center := col.get_center().x
	var line := Rect2(col.position,col.size)
	line.size.y = 27
	Portrait.line(canvas,brush,line,hero.name,22,Ink.GOLD,true)
	line.position.y += 27
	line.size.y = 39 if count else 49
	Portrait.line(canvas,brush,line,description[0],34 if count else 37,Ink.PAPER,true)
	var y := col.position.y+68
	if count:
		_faces(canvas,font,event,center,y,t)
	if description.size()>1:
		var extra := Rect2(col.position.x,y+7,col.size.x,34)
		if count:
			extra.position = Vector2(center-9,y+3)
			extra.size = Vector2(58,41)
		Portrait.line(canvas,font,extra,description[1],23,Ink.GOLD,true)
	elif not count:
		# The observer sees the shuttle and knot without either private tile.
		Ink.rule(canvas,Vector2(center,y+23),31,Ink.GOLD)
		Ink.diamond(canvas,Vector2(center,y+23),8,Ink.JADE)
		Ink.diamond(canvas,Vector2(center,y+23),4,Ink.INK)

static func _faces(canvas: CanvasItem, font: Font, event: Dictionary, center: float, y: float, t: float) -> void:
	var count: int = event.faces.size()
	var reveal: bool = event.skill=="predict_wait" and count==1
	var caption: bool = event.caption.contains(" · ")
	var width := 33.0
	# Public signs are already in the same sorted order for every observer.
	if event.skill=="predict_wait" and count==2:
		width *= maxf(0.05,smoothstep(0.04,0.27,t))
	for i in count:
		var x := center+(i-(count-1)*0.5)*(63 if event.edit else 39)
		if caption:
			x -= 29
		Art.face(canvas,Rect2(x-width/2,y,width,45),int(event.faces[i]))
	if event.edit:
		Art.centered(canvas,font,Rect2(center-15,y,30,45),"→",21,Ink.GOLD)
	if reveal:
		var stamp := Rect2(center-10,y-11,19,19).grow(4*(1.0-smoothstep(0.08,0.28,t)))
		Art.box(canvas,stamp,Ink.CINNABAR,3,Ink.PAPER)
		Art.centered(canvas,font,stamp,"中",17,Ink.PAPER)
