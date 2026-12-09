extends "res://scripts/main.gd"

const START := Vector3(0, -0.48, 47)
const OUTER := 33.0
const INNER := 15.0
const SEGMENTS := 64
const AMBER_POSITION := Vector3(0, -3.8, 0)
var amber: MeshInstance3D
var caption: Label
var carrying := false
var returning := false

func _ready() -> void:
	get_tree().set_meta("flaki_auto_start", true)
	super._ready()
	_shark_manager.end_demo()
	_flaki.position = START
	_camera_rig.position = START + Vector3.UP * 0.45
	_hud_canvas.hide()
	amber = MeshInstance3D.new()
	var stone := SphereMesh.new()
	stone.radial_segments = 7
	stone.rings = 3
	amber.mesh = stone
	amber.scale = Vector3(1.3, 0.85, 1.05)
	var resin := StandardMaterial3D.new()
	resin.albedo_color = Color(1.0, 0.52, 0.08)
	resin.emission_enabled = true
	resin.emission = Color(1.0, 0.38, 0.05)
	amber.material_override = resin
	amber.position = AMBER_POSITION
	add_child(amber)
	var layer := CanvasLayer.new()
	add_child(layer)
	caption = Label.new()
	layer.add_child(caption)
	caption.position = Vector2(20, 16)
	caption.add_theme_constant_override("outline_size", 6)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _build_bay() -> void:
	var bay := Node3D.new()
	bay.name = "ExpandedIcyBay"
	add_child(bay)
	var rock := _underwater_material(Color(0.19, 0.27, 0.30), 0.9, 0.24)
	rock.set_shader_parameter("terrain_blend", true)
	_coast.build(bay, rock, rock)
	var ice := _ice_cliff_material()
	var snow := _snow_material()
	preload("res://scripts/glacier_boundary.gd").build(bay, ice, snow)
	_build_ring(bay, OUTER, 0.0, rock, ice, snow)
	_build_ring(bay, INNER, PI * 0.5, rock, ice, snow)
	_build_water_reflections(bay)
	_create_water_surface(bay)

func _build_ring(parent: Node3D, radius: float, gate: float, rock: Material, ice: Material, snow: Material) -> void:
	# Continuous cross sections join beneath the seabed. The saddle tapers to
	# less than a metre thick, with a broad, level takeoff window on each side.
	var profiles: Array[PackedVector3Array] = []
	for i in SEGMENTS:
		var a := TAU * i / SEGMENTS
		var shoulder := smoothstep(0.22, 0.43, absf(angle_difference(a, gate)))
		var ridge := radius + shoulder * (sin(3*a) + 0.55*sin(7*a))
		var width := lerpf(0.35, 1.8 + 0.4*cos(5*a), shoulder)
		var crest := lerpf(0.06, 3.1 + 0.65*sin(5*a), shoulder)
		var dir := Vector3(sin(a), 0, cos(a))
		profiles.append(PackedVector3Array([
			dir*(ridge-width-2.5) + Vector3.DOWN*22,
			dir*(ridge-width-0.3) + Vector3.DOWN*(1.6+0.3*sin(4*a)),
			dir*(ridge-width) + Vector3.UP*crest,
			dir*(ridge+width) + Vector3.UP*(crest+0.15*shoulder),
			dir*(ridge+width+0.3) + Vector3.DOWN*(1.6+0.3*cos(3*a)),
			dir*(ridge+width+2.5) + Vector3.DOWN*22
		]))
	var mesh := ArrayMesh.new()
	for side in 5:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_material([rock, ice, snow, ice, rock][side])
		for i in SEGMENTS:
			var here := profiles[i]
			var next := profiles[(i+1)%SEGMENTS]
			for point in [here[side], next[side], here[side+1], next[side], next[side+1], here[side+1]]:
				surface.set_uv(Vector2(point.x + point.y, point.z + point.y)*0.2)
				surface.add_vertex(point)
		surface.generate_normals()
		surface.commit(mesh)
	var wall := MeshInstance3D.new()
	wall.mesh = mesh
	parent.add_child(wall)
	wall.create_trimesh_collision()
	# Lodged boulders mark the sealed channels on both approaches.
	for i in 18:
		var a := gate + (float(i % 9) - 4.0) * 0.08
		var side := -1.0 if i < 9 else 1.0
		var body := StaticBody3D.new()
		var distance := radius + side * (0.7 + 0.3*sin(i))
		body.position = Vector3(sin(a)*distance, -3.8 - 1.1*cos(i*2.0), cos(a)*distance)
		body.rotation.y = i * 1.7
		body.scale = Vector3(2.1, 1.5, 1.8)
		parent.add_child(body)
		var variant: int = i % _coast.rock_meshes.size()
		var visual := MeshInstance3D.new()
		visual.mesh = _coast.rock_meshes[variant]
		visual.material_override = rock
		body.add_child(visual)
		var collider := CollisionShape3D.new()
		collider.shape = COLD_SEABED._rock_shape_cache[variant]
		body.add_child(collider)

func _build_fish() -> void:
	_fish_manager = FishManager.new()
	add_child(_fish_manager)

func _build_ambient_life() -> void:
	pass

func _process(delta: float) -> void:
	super._process(delta)
	if not is_instance_valid(caption) or returning: return
	var radius := Vector2(_flaki.position.x, _flaki.position.z).length()
	var hint := "Найдите низкую седловину во льду."
	if not carrying:
		amber.rotate_y(delta * 0.8)
		if radius < INNER - 2:
			hint = "Нырните за янтарём в середине полыньи."
		elif radius < OUTER - 2:
			hint = "Обогните внутреннее кольцо до следующей седловины."
		if _flaki.position.distance_to(AMBER_POSITION) < 2.2:
			carrying = true
			amber.reparent(_flaki._head_root, false)
			amber.scale = Vector3(0.32, 0.22, 0.26)
			amber.position = Vector3(0, -0.28, -0.21)
	if carrying:
		hint = "Янтарь у Флэки! Вернитесь за внешнее кольцо."
		if radius > OUTER + 3 and _flaki.is_swimming():
			preload("res://scripts/campaign_progress.gd").save_flags(get_tree(), true, true, true)
			caption.text = "Янтарь добыт! Возвращаемся в бухту."
			returning = true
			get_tree().create_timer(2.0, false).timeout.connect(_return_home)
			return
	caption.text = "ЗАПЕРТЫЕ ПОЛЫНЬИ   •   " + hint + "\nРазгон у поверхности: W + Shift. За несколько метров до льда зажмите Space."

func _return_home() -> void:
	get_tree().set_meta("return_to_hub", true)
	get_tree().set_meta("flaki_auto_start", true)
	get_tree().change_scene_to_file("res://scenes/main.tscn")

func _on_pause_changed(paused: bool) -> void:
	super._on_pause_changed(paused)
	_hud_canvas.hide()
	if is_instance_valid(caption): caption.visible = not paused
