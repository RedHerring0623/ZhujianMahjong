extends RefCounted

# A cutout rig shares the original portrait texture. Build its geometry once,
# then pose rigid pieces at their joints using the skill replay clock.
const Parts = preload("res://ui/portrait_parts.gd")
const SIZE := Vector2(640,640)
static var rigs := {}

static func _points(coords: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in range(0,coords.size(),2):
		result.append(Vector2(coords[i],coords[i+1]))
	return result

static func _bounds(points: PackedVector2Array) -> Rect2:
	var box := Rect2(points[0],Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	return box

static func _mesh(pieces: Array, uv_rect := Rect2(Vector2.ZERO,SIZE), target := Rect2(Vector2.ZERO,SIZE), corners := PackedVector2Array()) -> ArrayMesh:
	var vertices := PackedVector2Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for points in pieces:
		var triangles := Geometry2D.triangulate_polygon(points)
		for index in triangles:
			indices.append(index+vertices.size())
		for p in points:
			vertices.append(p)
			if corners.is_empty():
				uv.append((uv_rect.position + (p-target.position)/target.size*uv_rect.size)/SIZE)
			else:
				uv.append(corners[uv.size()]/SIZE)
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_TEX_UV] = uv
	data[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	return mesh

static func _body(outlines: Array) -> ArrayMesh:
	# Cut through the interior of every articulated piece so no polygon passed
	# to triangulate_polygon contains a hole, even for the storyteller's hand.
	var seams := [0.0,SIZE.x]
	for path in outlines:
		seams.append(_bounds(path).get_center().x)
	seams.sort()
	var pieces := []
	for i in range(1,seams.size()):
		var x: float = seams[i-1]
		var y: float = seams[i]
		if y<=x: continue
		var strip := [_points([x,0,y,0,y,SIZE.y,x,SIZE.y])]
		for path in outlines:
			var remain := []
			for part in strip:
				remain.append_array(Geometry2D.clip_polygons(part,path))
			strip = remain
		pieces.append_array(strip)
	return _mesh(pieces)

static func _rig(key: String) -> Dictionary:
	if rigs.has(key):
		return rigs[key]
	var outlines := {}
	var layers := {}
	for part in Parts.CUTS[key]:
		var shape := _points(Parts.CUTS[key][part])
		outlines[part] = shape
	# A pendant is pinned over the canopy. Remove its painted silhouette from
	# that moving layer too, otherwise the knot appears twice as the cord swings.
	for part in outlines:
		var pieces := [outlines[part]]
		if part=="canopy":
			pieces = Geometry2D.clip_polygons(outlines.canopy,outlines.pendant)
		if part=="bell":
			pieces = Geometry2D.clip_polygons(outlines.bell,outlines.clapper)
		if part=="clapper":
			pieces = Geometry2D.clip_polygons(outlines.clapper,outlines.paper)
		if part!="thread" and part!="cord":
			layers[part] = _mesh(pieces)
	var lining := []
	for patch in Parts.LININGS[key]:
		var border := _points(patch[1])
		var pieces := []
		for path in outlines.values():
			pieces.append_array(Geometry2D.intersect_polygons(border,path))
		if not pieces.is_empty():
			lining.append(_mesh(pieces,patch[0],_bounds(border)))
	if Parts.SEAMS.has(key):
		var seam: Array = Parts.SEAMS[key]
		var full := Rect2(Vector2.ZERO,SIZE)
		lining.append(_mesh([_points(seam[0])],full,full,_points(seam[1])))
	var rig := {"body":_body(outlines.values()),"lining":lining,"layers":layers}
	rigs[key] = rig
	return rig

static func _hinge(x: float, y: float, angle: float) -> Transform2D:
	var pin := Vector2(x,y)
	return Transform2D(angle,pin-pin.rotated(angle))

# Each stroke settles back on the original painted pose. A damped follow-through
# belongs to the suspended weight, not the wrist that moves it.
static func _swing(t: float, at: float) -> float:
	var age := maxf(t-at,0.0)
	return sin(age*17)*exp(-age*6)

static func joints(key: String, t: float, reveal := false) -> Dictionary:
	match key:
		"drummer":
			var strike := smoothstep(.09,.42,t)-1.0
			var arm := _hinge(93,375,.069*strike-.013*_swing(t,.42))
			var mallet := arm*_hinge(242,509,.087*strike+.044*_swing(t,.4))
			return {"ribbon":_hinge(332,192,.17*_swing(t,.23)-.11*_swing(t,.53)),
				"mallet":mallet,"fringe":mallet*_hinge(435,590,-.058*_swing(t,.16)+.25*_swing(t,.46)),
				"arm":arm}
		"umbrella":
			var pull := smoothstep(.05,.24,t)-smoothstep(.24,.53,t)
			var canopy := _hinge(313,524,-.033*pull+.012*_swing(t,.49))
			return {"canopy":canopy,"pendant":canopy*_hinge(449,365,-.31*_swing(t,.17)+.23*_swing(t,.42)),
				"hand":_hinge(103,558,-.039*pull+.019*_swing(t,.5))}
		"weaver":
			var pick := 1.0-smoothstep(.08,.51,t)
			var forearm := _hinge(83,536,-.081*pick+.03*_swing(t,.51))
			return {"knot":_hinge(73,209,-.18*_swing(t,.31)),
				"wrist":_hinge(591,337,-.128*pick+.03*_swing(t,.51)),
				"shuttle":forearm*_hinge(147,399,.144*pick),"forearm":forearm}
		"chime":
			var bell := _hinge(173,163,.125*sin(t*10.5)*exp(-3.4*t))
			var clapper := bell*_hinge(190,351,-.27*_swing(t,.06))
			return {"bell":bell,"clapper":clapper,"paper":clapper*_hinge(197,405,.32*_swing(t,.12))}
		"storyteller":
			var hit := .31 if reveal else .47
			var lift := smoothstep(0,hit*.49,t)-smoothstep(hit*.49,hit,t)
			var hand := _hinge(189,380,-.097*lift+.072*_swing(t,hit))
			return {"sleeve":_hinge(153,455,-.03*lift+.038*_swing(t,hit)),
				"block":hand*_hinge(259,254,-.099*lift+.074*_swing(t,hit)),
				"hand":hand,"beads":_hinge(406,558,.17*_swing(t,hit))}
	return {}

static func paint(canvas: CanvasItem, texture: Texture2D, area: Rect2, key: String, t: float, reveal: bool) -> void:
	if not Parts.CUTS.has(key):
		canvas.draw_texture_rect(texture,area,false)
		return
	var rig := _rig(key)
	var pose := joints(key,t,reveal)
	var frame := Transform2D(0,area.size/SIZE,0,area.position)
	for patch in rig.lining:
		canvas.draw_mesh(patch,texture,frame)
	canvas.draw_mesh(rig.body,texture,frame)
	for part in pose:
		canvas.draw_mesh(rig.layers[part],texture,frame*pose[part])
	if key=="weaver":
		var tip: Vector2 = pose.wrist*Vector2(501,159)
		var start: Vector2 = pose.shuttle*Vector2(201,401)
		var thread := PackedVector2Array()
		for i in 33:
			var p := start.bezier_interpolate(Vector2(339,471),Vector2(468,281),tip,float(i)/32)
			thread.append(frame*p)
		canvas.draw_polyline(thread,Color("#ffda80"),1.15,true)
	elif key=="umbrella":
		var knot: Vector2 = pose.canopy*Vector2(449,361)
		var thumb: Vector2 = pose.hand*Vector2(405,351)
		for i in 2:
			canvas.draw_line(frame*(thumb+Vector2(0,4*i)),frame*knot,Color("#d69c55"),1.2,true)
