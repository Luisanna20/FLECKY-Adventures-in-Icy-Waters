extends RefCounted

const NAMES := ["Компас", "Фонарь", "Колокольчик"]

static func make(kind: int) -> Node3D:
	var root := Node3D.new()
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.92, 0.62, 0.22)
	brass.metallic = 0.53
	brass.roughness = 0.33
	var light := StandardMaterial3D.new()
	light.albedo_color = Color(1.0, 0.89, 0.61)
	light.emission_enabled = true
	light.emission = Color(0.76, 0.54, 0.18)
	match kind:
		0:
			_disc(root, brass, 0.46, 0.48, 0.15, 0.08)
			_disc(root, light, 0.405, 0.405, 0.025, 0.17)
			var needle := BoxMesh.new()
			needle.size = Vector3(0.08, 0.04, 0.63)
			var red := StandardMaterial3D.new()
			red.albedo_color = Color.FIREBRICK
			_part(root, needle, red, 0.21).rotation.y = 0.55
		1:
			_disc(root, brass, 0.28, 0.32, 0.13, 0.07)
			_disc(root, light, 0.19, 0.23, 0.48, 0.37)
			for i in 4:
				var bar := _disc(root, brass, 0.026, 0.026, 0.5, 0.37)
				bar.position += Vector3(cos(i*PI/2), 0, sin(i*PI/2))*0.24
			_disc(root, brass, 0.14, 0.32, 0.16, 0.69)
			_loop(root, brass, 0.86)
		2:
			_disc(root, brass, 0.32, 0.44, 0.12, 0.10)
			_disc(root, brass, 0.15, 0.32, 0.38, 0.35)
			_loop(root, brass, 0.64)
	return root

static func _loop(root: Node3D, mat: Material, y: float) -> void:
	var loop := TorusMesh.new()
	loop.inner_radius = 0.09
	loop.outer_radius = 0.15
	_part(root, loop, mat, y).rotation.x = PI/2

static func _disc(root: Node3D, mat: Material, top: float, bottom: float, height: float, y: float) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	return _part(root, mesh, mat, y)

static func _part(root: Node3D, mesh: Mesh, mat: Material, y: float) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	part.position.y = y
	root.add_child(part)
	return part
