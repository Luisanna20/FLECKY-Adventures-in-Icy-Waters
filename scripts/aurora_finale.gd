extends "res://scripts/main.gd"
## Sector 06 (Finale): Polar night beneath the aurora. Slip past two patrolling
## sharks, use ice floes and the central cave for cover, and awaken three aurora
## beacons with Flecky's voice (V).

const AURORA_SKY_SHADER := preload("res://shaders/aurora_sky.gdshader")
const BEACON_RESONANCE := preload("res://assets/audio/sfx/hermit_reply.wav")
const BEACON_POSITIONS := [
	Vector3(-28.0, -5.8, -10.0),
	Vector3(24.0, -6.2, -24.0),
	Vector3(22.0, -5.8, 20.0),
]
const FLOE_DATA := [
	[Vector3(-6.0, 0.20, 30.0), 5.8, 0.96],
	[Vector3(-22.0, 0.18, -19.0), 5.0, 0.90],
	[Vector3(14.0, 0.18, -30.0), 5.0, 0.90],
	[Vector3(29.0, 0.18, 11.0), 5.2, 0.92],
]
const PATROL_CENTERS := [
	Vector3(-12.0, -2.6, -12.0),
	Vector3(14.0, -2.8, 4.0),
]
const QUIET_DETECT := 12.5
const BOOST_DETECT := 19.5
const VOICE_DETECT := 26.5

var aurora_sky_material: ShaderMaterial
var beacons: Array[Dictionary] = []
var lit_count := 0
var sharks: Array[Dictionary] = []
var safe_floes: Array[Node3D] = []
var resonance_audio: AudioStreamPlayer3D
var player_hearts := 3
var player_invulnerable := 0.0
var voice_alert_time := 0.0
var feedback := ""
var feedback_time := 0.0
var finished := false
var patrol_clock := 0.0
var mission_layer: CanvasLayer
var caption: Label


class PatrolMarker extends Node3D:
	var text := ""
	var modulate := Color.WHITE
	var layer: CanvasLayer
	var caption: Label
	func _ready() -> void:
		layer = CanvasLayer.new()
		layer.layer = 19
		add_child(layer)
		caption = Label.new()
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.add_theme_font_size_override("font_size", 16)
		caption.add_theme_constant_override("outline_size", 5)
		caption.add_theme_color_override("font_outline_color", Color(0.01, 0.04, 0.06))
		layer.add_child(caption)
	func set_paused_hidden(hidden: bool) -> void:
		if is_instance_valid(layer):
			layer.visible = not hidden
	func _process(_delta: float) -> void:
		var camera := get_viewport().get_camera_3d()
		if not is_instance_valid(camera):
			caption.visible = false
			return
		var behind := camera.is_position_behind(global_position)
		caption.visible = is_visible_in_tree() and not text.is_empty()
		if not caption.visible:
			return
		caption.text = text
		caption.modulate = modulate
		caption.size = caption.get_minimum_size()
		caption.position = camera.unproject_position(global_position) - Vector2(caption.size.x * 0.5, caption.size.y)
		var viewport_size := get_viewport().get_visible_rect().size
		if behind or not Rect2(Vector2.ZERO, viewport_size).encloses(Rect2(caption.position, caption.size)):
			var local := camera.global_basis.inverse() * (global_position - camera.global_position)
			var bearing := Vector2(local.x, local.z).normalized()
			if bearing.length_squared() < 0.01:
				bearing = Vector2.DOWN
			var arrow := "↓ " if absf(bearing.y) > absf(bearing.x) and bearing.y > 0 else ("↑ " if absf(bearing.y) > absf(bearing.x) else ("← " if bearing.x < 0 else "→ "))
			caption.text = arrow + text
			caption.size = caption.get_minimum_size()
			var half := viewport_size * 0.5
			var room := half - caption.size * 0.5 - Vector2(16, 20)
			var distance := minf(room.x / maxf(absf(bearing.x), 0.001), room.y / maxf(absf(bearing.y), 0.001))
			caption.position = half + bearing * distance - caption.size * 0.5
			caption.position.y = maxf(caption.position.y, 96.0)


func _ready() -> void:
	get_tree().set_meta("flaki_auto_start", true)
	super._ready()
	_shark_manager.end_demo()
	_hud_canvas.hide()
	_apply_aurora_night_sky()
	_build_beacons()
	_build_patrol_sharks()
	_build_resonance_audio()
	_flaki.voice_played.connect(_on_aurora_voice)
	_build_caption()


func _apply_aurora_night_sky() -> void:
	if not is_instance_valid(_environment):
		return
	aurora_sky_material = ShaderMaterial.new()
	aurora_sky_material.shader = AURORA_SKY_SHADER
	aurora_sky_material.set_shader_parameter("zenith_color", Color(0.010, 0.038, 0.090))
	aurora_sky_material.set_shader_parameter("horizon_color", Color(0.055, 0.18, 0.27))
	aurora_sky_material.set_shader_parameter("lower_sky_color", Color(0.015, 0.06, 0.11))
	aurora_sky_material.set_shader_parameter("aurora_green", Color(0.18, 0.96, 0.64))
	aurora_sky_material.set_shader_parameter("aurora_cyan", Color(0.18, 0.76, 0.96))
	aurora_sky_material.set_shader_parameter("aurora_brightness", 1.32)
	aurora_sky_material.set_shader_parameter("aurora_speed", 0.065)
	aurora_sky_material.set_shader_parameter("sun_direction", Vector3(-0.26, 0.62, -0.74).normalized())
	aurora_sky_material.set_shader_parameter("sun_color", Color(0.76, 0.90, 1.0))
	aurora_sky_material.set_shader_parameter("sun_brightness", 0.25)
	var night_sky := Sky.new()
	night_sky.sky_material = aurora_sky_material
	_environment.sky = night_sky
	_environment.background_energy_multiplier = 1.05
	_environment.ambient_light_color = Color(0.24, 0.48, 0.60)
	_environment.ambient_light_energy = 0.64
	_environment.fog_light_color = Color(0.06, 0.21, 0.30)
	var sun := get_node_or_null("ColdSun") as DirectionalLight3D
	if is_instance_valid(sun):
		sun.light_color = Color(0.56, 0.78, 0.96)
		sun.light_energy = 0.88
	var water_ctrl := get_node_or_null("WaterEnvironmentController") as WaterEnvironmentController
	if is_instance_valid(water_ctrl):
		water_ctrl.night_mode = true


func _build_bay() -> void:
	var bay := Node3D.new()
	bay.name = "ExpandedIcyBay"
	add_child(bay)
	var ground := _underwater_material(Color(0.08, 0.22, 0.28), 0.92, 0.20)
	ground.set_shader_parameter("terrain_blend", true)
	_coast.build(bay, ground, ground)
	var ice := _ice_cliff_material()
	var snow := _snow_material()
	preload("res://scripts/glacier_boundary.gd").build(bay, ice, snow)
	var floe_ice := ShaderMaterial.new()
	floe_ice.shader = FLOE_ICE_SHADER
	floe_ice.set_shader_parameter("frost_normal", SNOW_NORMAL)
	for index in FLOE_DATA.size():
		var data: Array = FLOE_DATA[index]
		var floe_name := "IceFloe_00" if index == 0 else "AuroraFloe_%02d" % index
		_create_ice_floe(bay, floe_name, data[0], data[1], data[2], snow, floe_ice, float(index) * 1.4, index)
		safe_floes.append(bay.get_node(NodePath(floe_name)))
	# Central submerged shelter cave so Flecky has underwater stealth cover too.
	var shelter_cave := Node3D.new()
	shelter_cave.name = "CentralAuroraCave"
	shelter_cave.position = Vector3(-4.0, 0.0, 4.0)
	shelter_cave.rotation.y = deg_to_rad(25.0)
	bay.add_child(shelter_cave)
	NATURAL_CAVE.build(shelter_cave, _underwater_material(Color(0.06, 0.20, 0.28), 0.94, 0.16))
	shelter_cave.add_child(CAVE_SHELTER.new())
	var cave_glow := OmniLight3D.new()
	cave_glow.position = Vector3(0.0, -9.2, 5.2)
	cave_glow.light_color = Color(0.24, 0.88, 0.74)
	cave_glow.light_energy = 1.65
	cave_glow.omni_range = 10.0
	shelter_cave.add_child(cave_glow)
	# Clear boulders around beacons and central cave mouth.
	for rock in bay.find_children("CoastalBoulder_*", "StaticBody3D", true, false):
		var p: Vector3 = rock.global_position
		var blocked := Vector2(p.x - shelter_cave.position.x, p.z - shelter_cave.position.z).length() < 12.0
		for bp: Vector3 in BEACON_POSITIONS:
			if Vector2(p.x - bp.x, p.z - bp.z).length() < 6.0:
				blocked = true
				break
		if blocked:
			rock.free()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9062026
	for idx in 22:
		var angle := TAU * float(idx) / 22.0
		var pos := Vector2(cos(angle), sin(angle)) * rng.randf_range(16.0, 38.0)
		_spawn_underwater_plant(bay, idx % 2, pos, _coast.height_at(pos.x, pos.y), rng.randf_range(0.9, 1.5), rng)
	_build_water_reflections(bay)
	_create_water_surface(bay)


func _build_beacons() -> void:
	for index in BEACON_POSITIONS.size():
		var pos: Vector3 = BEACON_POSITIONS[index]
		var floor_y: float = _coast.height_at(pos.x, pos.z)
		var root := Node3D.new()
		root.name = "AuroraBeacon_%02d" % index
		root.position = Vector3(pos.x, floor_y, pos.z)
		add_child(root)

		var plinth := MeshInstance3D.new()
		var plinth_mesh := CylinderMesh.new()
		plinth_mesh.top_radius = 1.35
		plinth_mesh.bottom_radius = 1.85
		plinth_mesh.height = maxf(pos.y - floor_y - 0.6, 1.2)
		plinth_mesh.radial_segments = 8
		plinth.mesh = plinth_mesh
		plinth.material_override = _material(Color(0.11, 0.25, 0.32), 0.85)
		plinth.position.y = plinth_mesh.height * 0.5
		root.add_child(plinth)

		var crystal := MeshInstance3D.new()
		var shard := CylinderMesh.new()
		shard.top_radius = 0.0
		shard.bottom_radius = 0.68
		shard.height = 2.8
		shard.radial_segments = 6
		crystal.mesh = shard
		var crystal_mat := StandardMaterial3D.new()
		crystal_mat.albedo_color = Color(0.24, 0.54, 0.68)
		crystal_mat.roughness = 0.22
		crystal_mat.emission_enabled = true
		crystal_mat.emission = Color(0.12, 0.36, 0.52)
		crystal_mat.emission_energy_multiplier = 0.85
		crystal.material_override = crystal_mat
		crystal.position.y = plinth_mesh.height + 1.35
		root.add_child(crystal)

		var beam := MeshInstance3D.new()
		var beam_mesh := CylinderMesh.new()
		beam_mesh.top_radius = 0.95
		beam_mesh.bottom_radius = 0.55
		beam_mesh.height = 42.0
		beam_mesh.radial_segments = 12
		beam.mesh = beam_mesh
		var beam_mat := StandardMaterial3D.new()
		beam_mat.albedo_color = Color(0.22, 0.96, 0.72, 0.26)
		beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		beam.material_override = beam_mat
		beam.position.y = plinth_mesh.height + 21.5
		beam.visible = false
		root.add_child(beam)

		var beacon_light := OmniLight3D.new()
		beacon_light.light_color = Color(0.24, 0.68, 0.88)
		beacon_light.light_energy = 1.0
		beacon_light.omni_range = 10.0
		beacon_light.position.y = plinth_mesh.height + 1.6
		root.add_child(beacon_light)

		var tag := Label3D.new()
		tag.text = "МАЯК СИЯНИЯ %d • V" % (index + 1)
		tag.position = Vector3(0.0, plinth_mesh.height + 3.8, 0.0)
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.font_size = 42
		root.add_child(tag)

		beacons.append({
			"root": root,
			"target": pos,
			"crystal_mat": crystal_mat,
			"beam": beam,
			"light": beacon_light,
			"tag": tag,
			"lit": false,
		})


func _build_patrol_sharks() -> void:
	for index in PATROL_CENTERS.size():
		var shark := BayShark.new()
		shark.name = "NightShark_%02d" % index
		add_child(shark)
		shark.configure()
		shark.visible = true
		var angle := float(index) * PI
		var center: Vector3 = PATROL_CENTERS[index]
		shark.position = center + Vector3(cos(angle) * 14.0, 0.0, sin(angle) * 12.0)
		var marker := PatrolMarker.new()
		marker.text = "НОЧНАЯ АКУЛА"
		marker.position = Vector3(0.0, 2.2, 0.0)
		shark.add_child(marker)
		sharks.append({
			"node": shark,
			"marker": marker,
			"center": center,
			"phase": angle,
			"state": "patrol",
			"timer": 0.0,
			"recovery": 0.0,
			"last_seen": Vector3.ZERO,
		})


func _build_resonance_audio() -> void:
	resonance_audio = AudioStreamPlayer3D.new()
	resonance_audio.stream = BEACON_RESONANCE
	resonance_audio.unit_size = 24.0
	resonance_audio.max_distance = 140.0
	resonance_audio.volume_db = -1.5
	add_child(resonance_audio)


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


func _on_aurora_voice(origin: Vector3) -> void:
	if finished:
		return
	voice_alert_time = 2.6
	for entry in beacons:
		if entry.lit:
			continue
		var target: Vector3 = entry.target
		if origin.distance_to(target) <= 7.5:
			_ignite_beacon(entry)
			return
	_notify("Голос разнёсся по ночной воде — берегитесь акул!", 2.5)


func _ignite_beacon(entry: Dictionary) -> void:
	entry.lit = true
	lit_count += 1
	var mat: StandardMaterial3D = entry.crystal_mat
	mat.albedo_color = Color(0.32, 0.98, 0.74)
	mat.emission = Color(0.22, 0.96, 0.72)
	mat.emission_energy_multiplier = 2.4
	entry.beam.visible = true
	var light: OmniLight3D = entry.light
	light.light_color = Color(0.26, 0.98, 0.76)
	light.light_energy = 3.8
	light.omni_range = 18.0
	entry.tag.text = "МАЯК ЗАЖЖЁН ✓"
	if is_instance_valid(resonance_audio):
		resonance_audio.global_position = entry.target
		resonance_audio.play()
	if is_instance_valid(aurora_sky_material):
		aurora_sky_material.set_shader_parameter("aurora_brightness", 1.32 + float(lit_count) * 0.28)
	if lit_count >= beacons.size():
		_finish_finale()
	else:
		_notify("Маяк сияния зажжён (%d / %d)! Укройтесь на льдине или в гроте." % [lit_count, beacons.size()], 4.0)


func _finish_finale() -> void:
	finished = true
	_danger_active = false
	get_tree().set_meta("celebrate_aurora", true)
	preload("res://scripts/campaign_progress.gd").save_flags(get_tree(), true, true, true, true, true, true, true)
	for entry in sharks:
		entry.marker.text = ""
	caption.text = "НОЧЬ СЕВЕРНОГО СИЯНИЯ • Все 3 маяка зажжены!\nНебо вспыхнуло над бухтой — возвращаемся в штаб на праздник!"
	get_tree().create_timer(3.6, false).timeout.connect(_return_home)


func _process(delta: float) -> void:
	super._process(delta)
	if not is_instance_valid(_flaki) or not is_instance_valid(caption):
		return
	patrol_clock += delta
	player_invulnerable = maxf(player_invulnerable - delta, 0.0)
	voice_alert_time = maxf(voice_alert_time - delta, 0.0)
	feedback_time = maxf(feedback_time - delta, 0.0)
	if feedback_time <= 0.0:
		feedback = ""
	_update_sharks(delta)
	if not finished:
		_update_hud()


func _update_sharks(delta: float) -> void:
	var any_danger := false
	for index in sharks.size():
		var entry: Dictionary = sharks[index]
		var shark: BayShark = entry.node
		var marker: PatrolMarker = entry.marker
		if not is_instance_valid(shark):
			continue
		if finished:
			var away := Vector3(-48.0 if index == 0 else 48.0, -3.5, -42.0)
			shark.swim_towards(away, 5.5, delta)
			continue
		entry.recovery = maxf(float(entry.recovery) - delta, 0.0)
		var dist := shark.global_position.distance_to(_flaki.global_position)
		var detect_range := VOICE_DETECT if voice_alert_time > 0.0 else (BOOST_DETECT if _flaki._boosting_visual else QUIET_DETECT)

		if _flaki.is_safe_from_shark() or _flaki.is_transitioning():
			if entry.state in ["warning", "pursuit"]:
				entry.state = "retreat"
				entry.recovery = 2.8
		if entry.recovery > 0.0:
			entry.state = "retreat"
			var away_dir := shark.global_position - _flaki.global_position
			away_dir.y = 0.0
			if away_dir.length_squared() < 0.01:
				away_dir = Vector3.RIGHT
			shark.swim_towards(_flaki.global_position + away_dir.normalized() * 14.0 + Vector3.DOWN * 1.4, 4.2, delta)
		elif entry.state == "patrol":
			var phase: float = float(entry.phase) + patrol_clock * (0.28 + float(index) * 0.06)
			var center: Vector3 = entry.center
			var target := center + Vector3(cos(phase) * 15.0, sin(phase * 1.3) * 0.8, sin(phase) * 13.0)
			shark.swim_towards(target, 3.6, delta)
			if not _flaki.is_safe_from_shark() and dist < detect_range:
				entry.state = "warning"
				entry.timer = 1.8
				entry.last_seen = _flaki.global_position
		elif entry.state == "warning":
			entry.timer -= delta
			shark.swim_towards(_flaki.global_position, 2.2, delta)
			if dist > detect_range + 10.0:
				entry.state = "patrol"
			elif entry.timer <= 0.0:
				entry.state = "pursuit"
				entry.timer = 7.5
		elif entry.state == "pursuit":
			entry.timer -= delta
			var chase := _flaki.global_position
			chase.y = minf(chase.y, -0.9)
			shark.swim_towards(chase, 6.2, delta)
			if dist < 1.85 and player_invulnerable <= 0.0 and not _flaki.is_safe_from_shark():
				_bite_player(entry)
			elif dist > 28.0 or entry.timer <= 0.0:
				entry.recovery = 3.0
				entry.state = "retreat"
		else:
			entry.state = "patrol"

		for refuge in get_tree().get_nodes_in_group("shark_shelter"):
			refuge.keep_shark_out(shark)
		var radial := Vector2(shark.position.x, shark.position.z)
		if radial.length() > 56.0:
			radial = radial.normalized() * 56.0
			shark.position.x = radial.x
			shark.position.z = radial.y

		var danger: bool = entry.state in ["warning", "pursuit"]
		any_danger = any_danger or danger
		match entry.state:
			"warning":
				marker.text = "АКУЛА • ПРИСЛУШИВАЕТСЯ!"
				marker.modulate = Color(1.0, 0.78, 0.35)
			"pursuit":
				marker.text = "АКУЛА • ПОГОНЯ!"
				marker.modulate = Color(1.0, 0.38, 0.25)
			"retreat":
				marker.text = "АКУЛА • ОТХОДИТ"
				marker.modulate = Color(0.65, 0.88, 0.96)
			_:
				marker.text = "АКУЛА • ПАТРУЛЬ"
				marker.modulate = Color(0.65, 0.90, 0.95)
	_danger_active = any_danger


func _bite_player(entry: Dictionary) -> void:
	player_hearts -= 1
	player_invulnerable = 5.5
	entry.recovery = 3.2
	entry.state = "retreat"
	entry.node.play_bite()
	_on_player_bitten()
	_notify("Акула укусила! Укройтесь на ближайшей льдине (F) или в центральном гроте.", 3.5)
	if player_hearts <= 0:
		player_hearts = 3
		var zone := _find_nearest_safe_zone()
		if is_instance_valid(zone):
			_flaki.respawn_on_ice(zone.get_landing_position(), zone)
		_notify("Флэки спасена на льдине. Все зажжённые маяки сохранены!", 4.0)


func _find_nearest_safe_zone() -> IceExitZone:
	var best: IceExitZone
	var best_dist := INF
	for node in get_tree().get_nodes_in_group("ice_exit_zone"):
		var zone := node as IceExitZone
		if not is_instance_valid(zone):
			continue
		var d := zone.get_landing_position().distance_to(_flaki.global_position)
		if d < best_dist:
			best_dist = d
			best = zone
	return best


func _notify(msg: String, duration: float = 3.2) -> void:
	feedback = msg
	feedback_time = duration


func _update_hud() -> void:
	var near_unlit := false
	for entry in beacons:
		if not entry.lit and _flaki.global_position.distance_to(entry.target) <= 7.5:
			near_unlit = true
			break
	var state_line := feedback
	if state_line.is_empty():
		if _flaki.is_safe_from_shark():
			state_line = "В укрытии безопасно. Выждите патруль и плывите тихо (без Shift) к маякам."
		elif near_unlit:
			state_line = "Рядом погасший маяк! Нажмите V, чтобы зажечь его голосом!"
		else:
			state_line = "Подплывите к маякам и зажгите их голосом (V). Тихое плавание меньше привлекает акул."
	var hearts_str := ""
	for i in 3:
		hearts_str += "♥" if i < player_hearts else "♡"
	caption.text = "НОЧЬ СЕВЕРНОГО СИЯНИЯ   •   Маяки: %d / %d   •   %s\n%s\nF — льдина / вода   •   V — зажечь маяк" % [lit_count, beacons.size(), hearts_str, state_line]


func _return_home() -> void:
	get_tree().set_meta("return_to_hub", true)
	get_tree().set_meta("flaki_auto_start", true)
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _on_pause_changed(paused: bool) -> void:
	super._on_pause_changed(paused)
	_hud_canvas.hide()
	if is_instance_valid(mission_layer):
		mission_layer.visible = not paused
	for entry in sharks:
		if is_instance_valid(entry.marker):
			entry.marker.set_paused_hidden(paused)
