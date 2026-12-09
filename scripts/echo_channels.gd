extends RefCounted

# Each polyline is a swimmable channel. Shared cells form junctions.
const CHANNELS := [
	[Vector2i(2,4), Vector2i(1,4), Vector2i(1,3), Vector2i(2,3), Vector2i(2,2)],
	[Vector2i(2,2), Vector2i(1,2), Vector2i(0,2), Vector2i(0,1), Vector2i(0,0)],
	[Vector2i(2,2), Vector2i(3,2), Vector2i(3,1), Vector2i(2,1), Vector2i(2,0)],
	[Vector2i(3,2), Vector2i(4,2), Vector2i(4,1), Vector2i(4,0)],
	[Vector2i(2,4), Vector2i(3,4), Vector2i(4,4), Vector2i(4,3)],
	[Vector2i(1,3), Vector2i(0,3)],
	[Vector2i(1,2), Vector2i(1,1), Vector2i(1,0)]
]
const STEP := 14.0
const CAVE_CELLS := [Vector2i(0,0), Vector2i(2,0), Vector2i(4,0)]
const CAVE_RECESS := 7.0
var graph := AStar2D.new()
static var _wall_mesh: ArrayMesh
static var _wall_shape: ConcavePolygonShape3D

func build(parent: Node3D, material: Material) -> void:
	var cells: Dictionary = {}
	for channel in CHANNELS:
		var last := -1
		for cell: Vector2i in channel:
			var id := cell.y*5+cell.x
			cells[cell] = id
			if not graph.has_point(id): graph.add_point(id,(Vector2(cell)-Vector2(2,2))*STEP)
			if last>=0 and not graph.are_points_connected(last,id): graph.connect_points(last,id)
			last = id
	if _wall_mesh == null:
		var segments: Array[Vector4] = []
		for cell: Vector2i in cells:
			var id: int = cells[cell]
			var center := graph.get_point_position(id)
			for side in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
				var neighbor: Vector2i = cell+side
				if cells.has(neighbor):
					if id>cells[neighbor] or graph.are_points_connected(id,cells[neighbor]): continue
				var normal := Vector2(side)
				var axis := normal.orthogonal()
				var middle := center+normal*STEP*0.5
				var a := middle-axis*STEP*0.5
				var b := middle+axis*STEP*0.5
				if side == Vector2i.UP and cell in CAVE_CELLS:
					# Recess the northern wall behind the three cave bays so NaturalCaveShell stays unobstructed.
					var back_a := a + Vector2(0.0, -CAVE_RECESS)
					var back_b := b + Vector2(0.0, -CAVE_RECESS)
					segments.append(Vector4(a.x, a.y, back_a.x, back_a.y))
					segments.append(Vector4(back_a.x, back_a.y, back_b.x, back_b.y))
					segments.append(Vector4(back_b.x, back_b.y, b.x, b.y))
				else:
					segments.append(Vector4(a.x,a.y,b.x,b.y))
		_wall_mesh = _build_massif_mesh(segments)
		_wall_shape = _wall_mesh.create_trimesh_shape()
	var body := StaticBody3D.new()
	body.name = "ChannelWallsBody"
	parent.add_child(body)
	var ridge := MeshInstance3D.new()
	ridge.name = "ChannelWalls"
	ridge.mesh = _wall_mesh
	ridge.material_override = material
	parent.add_child(ridge)
	var collision := CollisionShape3D.new()
	collision.name = "ChannelWallsCollision"
	collision.shape = _wall_shape
	body.add_child(collision)

func route(from: Vector3, to: Vector3) -> PackedVector2Array:
	return graph.get_point_path(graph.get_closest_point(Vector2(from.x,from.z)),graph.get_closest_point(Vector2(to.x,to.z)))

# Sample the union of rounded ridges once. Shared contours continue around
# corners, branches and blind ends without any overlapping segment caps.
func _build_massif_mesh(segments: Array[Vector4]) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var field := {}
	var bounds := Rect2(segments[0].x,segments[0].y,0,0)
	var seg_a: Array[Vector2] = []
	var seg_b: Array[Vector2] = []
	var seg_min: Array[Vector2] = []
	var seg_max: Array[Vector2] = []
	for line in segments:
		var va := Vector2(line.x, line.y)
		var vb := Vector2(line.z, line.w)
		seg_a.append(va)
		seg_b.append(vb)
		seg_min.append(Vector2(minf(va.x, vb.x) - 5.5, minf(va.y, vb.y) - 5.5))
		seg_max.append(Vector2(maxf(va.x, vb.x) + 5.5, maxf(va.y, vb.y) + 5.5))
		bounds = bounds.expand(va).expand(vb)
	bounds = bounds.grow(6)
	var start := Vector2i(bounds.position.floor())
	var end := Vector2i(bounds.end.ceil())
	var seg_count := segments.size()
	for z in range(start.y,end.y+1):
		for x in range(start.x,end.x+1):
			var p := Vector2(x,z)
			var dist := INF
			for s in seg_count:
				var smin: Vector2 = seg_min[s]
				var smax: Vector2 = seg_max[s]
				if x < smin.x or x > smax.x or z < smin.y or z > smax.y:
					continue
				var closest := Geometry2D.get_closest_point_to_segment(p, seg_a[s], seg_b[s])
				dist = minf(dist, p.distance_squared_to(closest))
			field[p] = (sqrt(dist) if dist < INF else 10.0) - (3.05 + 0.46*sin(x*0.29+z*0.19) + 0.22*cos(z*0.44-x*0.32))
	for z in range(start.y,end.y):
		for x in range(start.x,end.x):
			var a := Vector2(x,z)
			var b := a+Vector2.RIGHT
			var c := a+Vector2.ONE
			var d := a+Vector2.DOWN
			_clip_face([a,b,c],field,surface)
			_clip_face([a,c,d],field,surface)
	var mesh := ArrayMesh.new()
	surface.index()
	surface.generate_normals()
	surface.commit(mesh)
	return mesh

func _clip_face(corners: Array, field: Dictionary, surface: SurfaceTool) -> void:
	var face := PackedVector2Array()
	var crossing := -1
	for i in 3:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i+1)%3]
		var inside: bool = field[a]<0
		if inside: face.append(a)
		if inside == (field[b]<0): continue
		# Use identical arithmetic on both sides of a shared edge.
		var first := a if a<b else b
		var last := b if a<b else a
		if inside: crossing = face.size()
		face.append(first.lerp(last,field[first]/(field[first]-field[last])))
	if face.is_empty(): return
	for i in range(1,face.size()-1):
		_triangle(surface,_layer(face[0],4),_layer(face[i],4),_layer(face[i+1],4))
		_triangle(surface,_layer(face[0],0),_layer(face[i+1],0),_layer(face[i],0))
	if crossing<0: return
	var left := face[crossing]
	var right := face[(crossing+1)%face.size()]
	for level in 4:
		var a := _layer(left,level)
		var b := _layer(right,level)
		var c := _layer(right,level+1)
		var d := _layer(left,level+1)
		_triangle(surface,a,b,d)
		_triangle(surface,b,c,d)

func _layer(p: Vector2, level: int) -> Vector3:
	var undulation := sin(p.x*0.19+p.y*0.13)+0.45*cos(p.y*0.37-p.x*0.09)
	var y: float = [-22.0,-10.5,-4.4,1.7,7.6][level]
	var shift := Vector2(sin(p.y*0.35+p.x*0.08+level),cos(p.x*0.31-p.y*0.07-level))*0.94
	return Vector3(p.x+shift.x,y+undulation*(1.3 if level==4 else 0.65),p.y+shift.y)

func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	for point: Vector3 in [a,b,c]:
		surface.set_uv(Vector2(point.x+point.y,point.z+point.y)*0.17)
		surface.add_vertex(point)
