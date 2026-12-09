extends RefCounted
## A continuous ice coast covers the terrain edge above and below the water.
## The collision uses the visible mesh, including the overhanging snow rim.

const SEGMENTS := 256

static func build(parent: Node3D, ice: Material, snow: Material) -> void:
	var noise := FastNoiseLite.new()
	noise.seed=519273
	noise.frequency=0.11
	noise.fractal_octaves=3
	var columns: Array[PackedVector3Array] = []
	for index in SEGMENTS:
		var angle := TAU*float(index)/SEGMENTS
		var radial := Vector3(cos(angle),0,sin(angle))
		var offset := sin(angle*3+0.4)*1.6+cos(angle*7-0.9)*0.8+sin(angle*11)*0.35
		offset += noise.get_noise_2d(radial.x*44,radial.z*44)*2.2
		var crest := 8+sin(angle*3)*2.4+cos(angle*8+0.6)*1.1
		crest += noise.get_noise_2d(radial.x*70,radial.z*70)*3.5
		var groove := pow(0.5+0.5*sin(angle*43+offset),8.0)*0.9
		var radii := [64.0,63.6,64.6,65.2,65.8,66.3,72.0,82.0,84.0]
		var heights := [-17.0,-10.0,-4.0,-0.4,crest-0.7,crest,crest+1.1,crest-0.3,-17.0]
		var points := PackedVector3Array()
		for row in radii.size():
			var radius: float = radii[row]+offset
			if row>0 and row<5:
				radius += groove+sin(angle*19+row*1.2)*0.20
			points.append(radial*radius+Vector3.UP*heights[row])
		columns.append(points)
	var mesh := ArrayMesh.new()
	_add_surface(mesh,columns,0,5,ice)
	_add_surface(mesh,columns,5,7,snow)
	_add_surface(mesh,columns,7,8,ice)
	var body := StaticBody3D.new()
	body.name="MissionGlacier"
	parent.add_child(body)
	var visual := MeshInstance3D.new()
	visual.name="ContinuousIceCoast"
	visual.mesh=mesh
	body.add_child(visual)
	var collision := CollisionShape3D.new()
	collision.shape=mesh.create_trimesh_shape()
	body.add_child(collision)

static func _add_surface(mesh: ArrayMesh, columns: Array[PackedVector3Array], first: int, last: int, material: Material) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(first,last+1):
		for column in SEGMENTS+1:
			var point := columns[column%SEGMENTS][row]
			surface.set_uv(Vector2(float(column)/SEGMENTS*48.0,float(row)*0.5))
			surface.add_vertex(point)
	for row in last-first:
		for column in SEGMENTS:
			var a := row*(SEGMENTS+1)+column
			var b := a+1
			var c := b+SEGMENTS+1
			var d := a+SEGMENTS+1
			for index in [a,c,b,a,d,c]: surface.add_index(index)
	surface.generate_normals()
	surface.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count()-1,material)
