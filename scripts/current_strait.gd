extends "res://scripts/main.gd"
## Sector 05: Sprint through a narrow icy strait using Shift boosts between
## pulsing head-currents, taking shelter behind rock breakwaters.

const START := Vector3(0.0, -4.2, 37.5)
const GOAL_POSITION := Vector3(0.0, -5.2, -35.5)
const SHELTER_ROCKS := [
	Vector2(-4.8, 22.0),
	Vector2(4.8, 9.0),
	Vector2(-4.8, -4.0),
	Vector2(4.8, -17.0),
	Vector2(-3.6, -26.5),
]
const SHELL_POSITIONS := [
	Vector3(-4.8, -6.2, 16.5),
	Vector3(4.8, -6.4, 3.5),
	Vector3(-4.8, -6.2, -9.5),
]
const CALM_END := 4.4
const WARN_END := 5.7
const CYCLE_DURATION := 9.6

var cycle_time := 0.0
var current_phase := "calm"
var current_strength := 0.0
var sheltered := false
var collected := 0
var finished := false
var shells: Array[Node3D] = []
var shell_taken: Array[bool] = []
var stream_emitters: Array[GPUParticles3D] = []
var goal_ring: MeshInstance3D
var goal_light: OmniLight3D
var caption: Label
var mission_layer: CanvasLayer


func _ready() -> void:
	get_tree().set_meta("flaki_auto_start", true)
	super._ready()
	_shark_manager.end_demo()
	_hud_canvas.hide()
	_flaki.position = START
	_flaki.rotation.y = 0.0
	_camera_rig.position = START + Vector3.UP * 0.45
	_build_shells()
	_build_goal()
	_build_current_visuals()
	_build_caption()


func _build_bay() -> void:
	var bay := Node3D.new()
	bay.name = "ExpandedIcyBay"
	add_child(bay)
	var ground := _underwater_material(Color(0.14, 0.29, 0.34), 0.90, 0.26)
	ground.set_shader_parameter("terrain_blend", true)
	_coast.build(bay, ground, ground)
	# Clear seeded coastal boulders out of the central strait channel.
	for rock in bay.find_children("CoastalBoulder_*", "StaticBody3D", true, false):
		var pos: Vector3 = rock.global_position
		if absf(pos.x) < 15.0 and pos.z > -42.0 and pos.z < 44.0:
			rock.free()
	var ice := _ice_cliff_material()
	var snow := _snow_material()
	preload("res://scripts/glacier_boundary.gd").build(bay, ice, snow)
	_build_canyon_walls(bay, ground, ice, snow)
	_build_shelter_rocks(bay, ground)
	_build_strait_kelp(bay)
	_build_water_reflections(bay)
	_create_water_surface(bay)


func _build_canyon_walls(bay: Node3D, rock: Material, ice: Material, snow: Material) -> void:
	# Two continuous ice-rock flanks funnel the player through the strait (x in [-14, 14]).
	for side: float in [-1.0, 1.0]:
		var wall := StaticBody3D.new()
		wall.name = "StraitWall_%s" % ("West" if side < 0.0 else "East")
		wall.position = Vector3(side * 28.0, -3.5, 0.0)
		bay.add_child(wall)
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(28.0, 24.0, 96.0)
		col.shape = box
		wall.add_child(col)
		var rng := RandomNumberGenerator.new()
		rng.seed = 44107 if side < 0.0 else 88213
		for step in 16:
			var z := -42.0 + float(step) * 5.6
			var x_edge := side * (14.2 + rng.randf_range(0.0, 2.4))
			var spire_h := rng.randf_range(16.0, 23.0)
			var spire_r := rng.randf_range(3.6, 5.4)
			var spire := MeshInstance3D.new()
			var mesh := CylinderMesh.new()
			mesh.top_radius = spire_r * rng.randf_range(0.42, 0.68)
			mesh.bottom_radius = spire_r
			mesh.height = spire_h
			mesh.radial_segments = 7
			spire.mesh = mesh
			spire.material_override = ice
			spire.position = Vector3(x_edge - side * 28.0, -14.0 + spire_h * 0.5 + 3.5, z)
			spire.rotation_degrees.z = rng.randf_range(-5.0, 5.0)
			wall.add_child(spire)
			var cap := MeshInstance3D.new()
			var cap_mesh := CylinderMesh.new()
			cap_mesh.top_radius = mesh.top_radius * 1.04
			cap_mesh.bottom_radius = mesh.top_radius * 1.15
			cap_mesh.height = 0.48
			cap_mesh.radial_segments = 7
			cap.mesh = cap_mesh
			cap.material_override = snow
			cap.position = spire.position + Vector3(0.0, spire_h * 0.5 + 0.14, 0.0)
			wall.add_child(cap)
			# Submerged buttress foot along the base of the canyon wall.
			var foot := MeshInstance3D.new()
			var v: int = step % _coast.rock_meshes.size()
			foot.mesh = _coast.rock_meshes[v]
			foot.material_override = rock
			foot.position = Vector3(x_edge - side * 28.0 - side * 1.2, -9.2, z)
			foot.scale = Vector3(3.2, 3.6, 3.4)
			wall.add_child(foot)


func _build_shelter_rocks(bay: Node3D, rock_mat: Material) -> void:
	for index in SHELTER_ROCKS.size():
		var site: Vector2 = SHELTER_ROCKS[index]
		var floor_y: float = _coast.height_at(site.x, site.y)
		var variant: int = (index * 3 + 1) % _coast.rock_meshes.size()
		var body := StaticBody3D.new()
		body.name = "ShelterRock_%02d" % index
		body.add_to_group("current_shelter")
		body.position = Vector3(site.x, floor_y + 4.2, site.y)
		body.scale = Vector3(3.5, 5.6, 2.5)
		bay.add_child(body)
		var visual := MeshInstance3D.new()
		visual.mesh = _coast.rock_meshes[variant]
		visual.material_override = rock_mat
		body.add_child(visual)
		var collider := CollisionShape3D.new()
		collider.shape = COLD_SEABED._rock_shape_cache[variant]
		body.add_child(collider)
		# Soft marker crystal on the sheltered south face so cover spots read clearly.
		var marker := MeshInstance3D.new()
		var shard := CylinderMesh.new()
		shard.top_radius = 0.0
		shard.bottom_radius = 0.12
		shard.height = 0.42
		shard.radial_segments = 6
		marker.mesh = shard
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.35, 0.90, 0.84)
		mat.emission_enabled = true
		mat.emission = Color(0.18, 0.72, 0.68)
		mat.emission_energy_multiplier = 0.9
		marker.material_override = mat
		marker.position = Vector3(0.0, 0.15, 0.92)
		marker.rotation_degrees.x = 32.0
		body.add_child(marker)


func _build_strait_kelp(bay: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 60911
	for index in 26:
		var side := -1.0 if index % 2 == 0 else 1.0
		var pos := Vector2(side * rng.randf_range(8.5, 12.2), rng.randf_range(-34.0, 34.0))
		_spawn_underwater_plant(bay, index % 2, pos, _coast.height_at(pos.x, pos.y), rng.randf_range(0.9, 1.5), rng)


func _build_shells() -> void:
	for index in SHELL_POSITIONS.size():
		var shell := make_shell_mesh()
		shell.name = "WindShell_%02d" % index
		shell.position = SHELL_POSITIONS[index]
		add_child(shell)
		var tag := Label3D.new()
		tag.text = "РАКУШКА %d" % (index + 1)
		tag.position = Vector3.UP * 1.15
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.font_size = 38
		shell.add_child(tag)
		var glow := OmniLight3D.new()
		glow.light_color = Color(0.98, 0.84, 0.62)
		glow.light_energy = 1.4
		glow.omni_range = 7.0
		shell.add_child(glow)
		shells.append(shell)
		shell_taken.append(false)


static func make_shell_mesh() -> Node3D:
	var root := Node3D.new()
	var pearl := StandardMaterial3D.new()
	pearl.albedo_color = Color(0.97, 0.89, 0.82)
	pearl.roughness = 0.22
	pearl.metallic = 0.18
	pearl.emission_enabled = true
	pearl.emission = Color(0.92, 0.72, 0.56)
	pearl.emission_energy_multiplier = 0.65
	var rim := StandardMaterial3D.new()
	rim.albedo_color = Color(0.92, 0.64, 0.54)
	rim.roughness = 0.34
	for rib in 5:
		var fan := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.04
		cone.bottom_radius = 0.18
		cone.height = 0.62
		cone.radial_segments = 8
		fan.mesh = cone
		fan.material_override = pearl if rib % 2 == 0 else rim
		fan.rotation_degrees.z = -38.0 + float(rib) * 19.0
		fan.position = Vector3(sin(deg_to_rad(-38.0 + float(rib) * 19.0)) * 0.14, 0.24, 0.0)
		root.add_child(fan)
	var orb := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.14
	sphere.height = 0.28
	orb.mesh = sphere
	var orb_mat := StandardMaterial3D.new()
	orb_mat.albedo_color = Color(0.86, 0.99, 1.0)
	orb_mat.emission_enabled = true
	orb_mat.emission = Color(0.54, 0.95, 1.0)
	orb_mat.emission_energy_multiplier = 1.5
	orb.material_override = orb_mat
	orb.position = Vector3(0.0, 0.24, 0.15)
	root.add_child(orb)
	return root


func _build_goal() -> void:
	var goal_node := Node3D.new()
	goal_node.name = "QuietCoveGoal"
	goal_node.position = GOAL_POSITION
	add_child(goal_node)
	goal_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 2.4
	torus.outer_radius = 2.85
	torus.rings = 32
	torus.ring_segments = 10
	goal_ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.32, 0.95, 0.86, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.20, 0.86, 0.78)
	mat.emission_energy_multiplier = 1.4
	goal_ring.material_override = mat
	goal_ring.rotation_degrees.x = 90.0
	goal_node.add_child(goal_ring)
	goal_light = OmniLight3D.new()
	goal_light.light_color = Color(0.30, 0.95, 0.86)
	goal_light.light_energy = 2.4
	goal_light.omni_range = 14.0
	goal_node.add_child(goal_light)
	var tag := Label3D.new()
	tag.text = "ТИХАЯ ЗАВОДЬ"
	tag.position = Vector3.UP * 3.4
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 44
	goal_node.add_child(tag)


func _build_current_visuals() -> void:
	for lane_z in [-22.0, 2.0, 24.0]:
		var particles := GPUParticles3D.new()
		particles.name = "CurrentStream_%d" % int(lane_z)
		particles.amount = 96
		particles.lifetime = 2.6
		particles.randomness = 0.45
		particles.position = Vector3(0.0, -5.5, lane_z)
		particles.visibility_aabb = AABB(Vector3(-16.0, -8.0, -24.0), Vector3(32.0, 16.0, 48.0))
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(11.5, 4.2, 8.0)
		pm.direction = Vector3(0.0, 0.0, 1.0)
		pm.spread = 6.0
		pm.gravity = Vector3.ZERO
		pm.initial_velocity_min = 4.5
		pm.initial_velocity_max = 9.5
		pm.scale_min = 0.55
		pm.scale_max = 1.25
		pm.color = Color(0.70, 0.94, 1.0, 0.58)
		particles.process_material = pm
		var streak := BoxMesh.new()
		streak.size = Vector3(0.05, 0.05, 0.72)
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.75, 0.96, 1.0, 0.52)
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		streak.material = sm
		particles.draw_pass_1 = streak
		add_child(particles)
		stream_emitters.append(particles)


func _build_caption() -> void:
	mission_layer = CanvasLayer.new()
	mission_layer.layer = 20
	add_child(mission_layer)
	caption = Label.new()
	caption.position = Vector2(20, 16)
	caption.add_theme_font_size_override("font_size", 18)
	caption.add_theme_constant_override("outline_size", 6)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mission_layer.add_child(caption)


func _build_fish() -> void:
	_fish_manager = FishManager.new()
	add_child(_fish_manager)


func _build_ambient_life() -> void:
	pass


func _physics_process(delta: float) -> void:
	if finished or not is_instance_valid(_flaki):
		return
	cycle_time = fmod(cycle_time + delta, CYCLE_DURATION)
	if cycle_time < CALM_END:
		current_phase = "calm"
		current_strength = 0.85
	elif cycle_time < WARN_END:
		current_phase = "warning"
		current_strength = lerpf(0.85, 5.0, (cycle_time - CALM_END) / (WARN_END - CALM_END))
	else:
		current_phase = "surge"
		current_strength = 11.8

	sheltered = _is_sheltered_from_current()
	var in_channel := _flaki.position.z > -32.0 and _flaki.position.z < 36.5 and absf(_flaki.position.x) < 15.0
	if _flaki.is_swimming() and in_channel and not sheltered:
		_flaki.velocity.z = minf(_flaki.velocity.z + current_strength * delta * 2.2, 8.6)
		if current_phase == "surge":
			# Sustained surge visibly pushes Flecky south unless braced behind rock cover.
			_flaki.position.z = minf(_flaki.position.z + 3.2 * delta, 40.5)


func _process(delta: float) -> void:
	super._process(delta)
	if not is_instance_valid(caption):
		return
	var stream_scale := 0.45 if current_phase == "calm" else (1.0 if current_phase == "warning" else 1.85)
	for emitter in stream_emitters:
		if is_instance_valid(emitter):
			emitter.speed_scale = stream_scale
	if is_instance_valid(goal_ring):
		goal_ring.rotate_z(delta * 0.9)
	if finished:
		return
	for index in shells.size():
		if shell_taken[index]:
			continue
		var shell := shells[index]
		if not is_instance_valid(shell):
			continue
		shell.rotate_y(delta * 1.1)
		if _flaki.global_position.distance_to(shell.global_position) < 2.6:
			shell_taken[index] = true
			collected += 1
			shell.hide()
			_flaki.play_catch_animation()
			if is_instance_valid(_fish_manager):
				_fish_manager._play_catch_sound(shell.global_position)
	if collected == shells.size() and _flaki.global_position.distance_to(GOAL_POSITION) < 4.5:
		finished = true
		preload("res://scripts/campaign_progress.gd").save_flags(get_tree(), true, true, true, true, true, true)
		caption.text = "ПРОЛИВ ТЕЧЕНИЙ • Все ракушки собраны, Флэки в тихой заводи!\nВозвращаемся в бухту."
		get_tree().create_timer(2.5, false).timeout.connect(_return_home)
		return
	var status_line := ""
	if sheltered:
		status_line = "Укрытие за скалой — поток не достаёт."
	elif current_phase == "calm":
		status_line = "Окно затишья — жмите Shift и прорывайтесь вперёд!"
	elif current_phase == "warning":
		status_line = "Течение нарастает — прижмитесь с южной стороны скалы!"
	else:
		status_line = "ШКВАЛ ТЕЧЕНИЯ! Прячьтесь за скалой, иначе снесёт назад!"
	var goal_line := (
		"Соберите 3 ракушки ветра по пути к северной заводи."
		if collected < shells.size()
		else "Все ракушки у Флэки! Прорывайтесь в светящуюся Тихую заводь на севере."
	)
	caption.text = "ПРОЛИВ ТЕЧЕНИЙ   •   Ракушки: %d / %d\n%s\n%s" % [collected, shells.size(), status_line, goal_line]


func _is_sheltered_from_current() -> bool:
	if not is_instance_valid(_flaki):
		return false
	if _flaki.is_on_ice():
		return true
	var space := get_world_3d().direct_space_state
	for x_offset in [-0.5, 0.0, 0.5]:
		var origin := _flaki.global_position + Vector3(x_offset, 0.0, 0.0)
		var ray := PhysicsRayQueryParameters3D.create(origin, origin + Vector3(0.0, 0.0, -6.5), 1, [_flaki.get_rid()])
		var hit := space.intersect_ray(ray)
		if not hit.is_empty() and is_instance_valid(hit.collider) and hit.collider.is_in_group("current_shelter"):
			return true
	return false


func _return_home() -> void:
	get_tree().set_meta("return_to_hub", true)
	get_tree().set_meta("flaki_auto_start", true)
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_pause_changed(paused: bool) -> void:
	super._on_pause_changed(paused)
	_hud_canvas.hide()
	if is_instance_valid(mission_layer):
		mission_layer.visible = not paused
