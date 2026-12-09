extends "res://scripts/main.gd"

const MOUTHS := [Vector2(-28,-25), Vector2(0,-25), Vector2(28,-25)]
const START := Vector3(0,-5.5,28)
var channels := preload("res://scripts/echo_channels.gd").new()
var caves: Array[Node3D] = []
var home: Node3D
var hermit: AmbientOctopus
var reply: AudioStreamPlayer3D
var glow: Sprite3D
var light: OmniLight3D
var caption: Label
var delay := -1.0
var pulse_age := 3.0
var answered := false
var found := false

func _ready() -> void:
	get_tree().set_meta("flaki_auto_start",true)
	super._ready()
	_shark_manager.end_demo()
	_flaki.position = START
	_camera_rig.position = START + Vector3.UP*0.45
	_hud_canvas.hide()
	$WaterEnvironmentController.underwater_fog_multiplier = 3.0
	home = caves.pick_random()
	hermit = AmbientOctopus.new()
	home.add_child(hermit)
	hermit.configure(home.to_global(Vector3(0,-11.3,6.3)),home.rotation.y+PI,true,_flaki)
	hermit.scale = Vector3.ONE*0.8
	_build_reply()
	_flaki.voice_played.connect(_on_call)
	var layer := CanvasLayer.new()
	add_child(layer)
	caption = Label.new()
	layer.add_child(caption)
	caption.position = Vector2(20,16)
	caption.add_theme_constant_override("outline_size",6)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.text = "ЭХО В ЛЕДЯНЫХ ГРОТАХ\nИщите проход между ледяными стенами. На развилке позовите (V)."

func _build_bay() -> void:
	var bay := Node3D.new()
	bay.name = "ExpandedIcyBay"
	add_child(bay)
	var stone := _underwater_material(Color(0.18,0.29,0.35),0.9,0.24)
	stone.set_shader_parameter("terrain_blend",true)
	_coast.build(bay,stone,stone)
	preload("res://scripts/glacier_boundary.gd").build(bay,_ice_cliff_material(),_snow_material())
	var ice := _ice_cliff_material()
	var wall := ShaderMaterial.new()
	wall.shader = preload("res://shaders/echo_wall.gdshader")
	wall.set_shader_parameter("bedrock",COAST_ROCK_DIFFUSE)
	wall.set_shader_parameter("frost",SNOW_DIFFUSE)
	channels.build(bay,wall)
	var plants := RandomNumberGenerator.new()
	plants.seed = 5531
	# Kelp on the west turn and a split ice spur at the central fork
	# give the player bearings on the way back from a blind arm.
	for j in 14:
		var bed := Vector2(-17.5+plants.randf_range(-1.2,1.2),16+plants.randf_range(-4,4))
		_spawn_underwater_plant(bay,j%2,bed,_coast.height_at(bed.x,bed.y),plants.randf_range(1.2,2.1),plants)
	for j in 2:
		var x := -3.3-j*1.05
		var z := -3.6+j*1.3
		var spur_name := "SplitIceSpur%d" % j
		var variant: int = absi(spur_name.hash()) % _coast.rock_meshes.size()
		var spur_body := StaticBody3D.new()
		spur_body.name = spur_name
		spur_body.position = Vector3(x,_coast.height_at(x,z)+2,z)
		spur_body.rotation.y = j*0.83
		spur_body.scale = Vector3(2.8,8.5-2*j,2.1)*0.5
		bay.add_child(spur_body)
		var spur_mesh := MeshInstance3D.new()
		spur_mesh.mesh = _coast.rock_meshes[variant]
		spur_mesh.material_override = ice
		spur_body.add_child(spur_mesh)
		var spur_collider := CollisionShape3D.new()
		spur_collider.shape = COLD_SEABED._rock_shape_cache[variant]
		spur_body.add_child(spur_collider)
	for i in MOUTHS.size():
		var mouth: Vector2 = MOUTHS[i]
		var cave := Node3D.new()
		bay.add_child(cave)
		cave.position = Vector3(mouth.x,_coast.height_at(mouth.x,mouth.y)+14.1,mouth.y)
		cave.rotation.y = PI
		cave.scale = Vector3(1.0+0.10*i,1,0.93+0.09*i)
		NATURAL_CAVE.build(cave,_underwater_material(Color(0.15+0.03*i,0.33,0.39),0.85,0.26))
		# Frozen teeth along the lip leave a clear channel beneath the arch.
		var frost := _ice_cliff_material()
		for j in range(5+i):
			var tooth := MeshInstance3D.new()
			var shard := CylinderMesh.new()
			var x := -2.9 + 5.8*j/(4.0+i)
			shard.top_radius = 0.24+0.09*cos(j+i)
			shard.bottom_radius = 0.035
			shard.height = 0.48+0.8*absf(sin(j*1.7+i))
			shard.radial_segments = 6
			tooth.mesh = shard
			tooth.material_override = frost
			tooth.position = Vector3(x,-14.5+8.1*sqrt(1.0-pow(x/3.8,2))-shard.height*0.38,-0.85)
			tooth.rotation.z = 0.12*sin(j)
			cave.add_child(tooth)
		caves.append(cave)
	# Give each entrance an unobstructed swim channel through the shared seabed.
	for rock in bay.find_children("CoastalBoulder_*","StaticBody3D",true,false):
		var horizontal := Vector2(rock.global_position.x,rock.global_position.z)
		var nearest := channels.graph.get_closest_point(horizontal)
		if horizontal.distance_to(channels.graph.get_point_position(nearest)) < 9:
			rock.free()
			continue
		for cave in caves:
			var p := cave.to_local(rock.global_position)
			if absf(p.x)<8 and p.z>-7 and p.z<13:
				rock.free()
				break
	_build_water_reflections(bay)
	_create_water_surface(bay)

func _build_fish() -> void:
	_fish_manager = FishManager.new()
	add_child(_fish_manager)

func _build_ambient_life() -> void:
	pass

func _build_reply() -> void:
	reply = AudioStreamPlayer3D.new()
	reply.stream = preload("res://assets/audio/sfx/hermit_reply.wav")
	reply.unit_size = 24
	reply.max_distance = 145
	reply.volume_db = -2
	home.add_child(reply)
	reply.position = Vector3(0,-10,0.6)
	light = OmniLight3D.new()
	light.light_color = Color(0.24,0.66,1)
	light.light_energy = 0
	light.omni_range = 15
	home.add_child(light)
	light.position = Vector3(0,-10.2,1.2)
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0,0.30,1.0])
	gradient.colors = PackedColorArray([Color(0.68,0.92,1,0.86),Color(0.24,0.62,1,0.38),Color(0.14,0.44,1,0)])
	var mist := GradientTexture2D.new()
	mist.gradient = gradient
	mist.width = 128
	mist.height = 128
	mist.fill = GradientTexture2D.FILL_RADIAL
	mist.fill_from = Vector2(0.5,0.5)
	mist.fill_to = Vector2(1,0.5)
	glow = Sprite3D.new()
	glow.texture = mist
	glow.pixel_size = 0.034
	glow.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	glow.modulate.a = 0
	home.add_child(glow)
	glow.position = Vector3(0,-10.5,1.2)

func _pick_echo_source(origin: Vector3, path: PackedVector2Array) -> Vector3:
	var cave_mouth := home.to_global(Vector3(0,-10.5,1.2))
	if path.size() <= 1:
		return cave_mouth
	var target_y := lerpf(clampf(origin.y,-9.8,-6.2),-10.4,0.55)
	var space := get_world_3d().direct_space_state
	var best := Vector3.ZERO
	var has_best := false
	for index in range(1, path.size()):
		var is_goal := index == path.size() - 1
		var candidate := cave_mouth if is_goal else Vector3(path[index].x, target_y, path[index].y)
		var dist := origin.distance_to(candidate)
		if dist > 30.0:
			if not has_best:
				best = origin.lerp(candidate, 20.0 / dist)
				has_best = true
			break
		var ray := PhysicsRayQueryParameters3D.create(origin, candidate, 1, [_flaki.get_rid()])
		if space.intersect_ray(ray).is_empty():
			best = candidate
			has_best = true
		else:
			if has_best and origin.distance_to(best) >= 10.0:
				# Tuck the glow slightly into the next turn so light spills out from around the corner.
				best = best.lerp(candidate, 0.22)
			elif not has_best:
				best = candidate
				has_best = true
			break
	return best if has_best else cave_mouth

func _on_call(origin: Vector3) -> void:
	if found or delay>=0 or pulse_age<1.9: return
	if origin.y>-1.0:
		caption.text = "Нырните чуть глубже и позовите снова (V)."
		return
	# Let the call round the corner. Sound and light come back from the
	# farthest visible turn down the open passage, or directly from the grotto mouth.
	var path := channels.route(origin,home.position)
	var source := _pick_echo_source(origin, path)
	pulse_age = 2.4
	glow.modulate.a = 0
	glow.scale = Vector3.ONE
	light.light_energy = 0
	reply.global_position = source
	glow.global_position = source
	light.global_position = source + Vector3.UP*0.6
	delay = clampf(origin.distance_to(hermit.global_position)/45.0,0.35,1.5)
	caption.text = "Прислушайтесь…"

func _process(delta: float) -> void:
	super._process(delta)
	if not is_instance_valid(reply) or found: return
	if delay>=0:
		delay -= delta
		if delay<=0:
			delay = -1
			pulse_age = 0
			answered = true
			reply.play()
			caption.text = "Отзвук пришёл из глубины прохода. За поворотом можно позвать снова (V)."
	pulse_age = minf(2.4,pulse_age+delta)
	var strength := smoothstep(0,0.42,pulse_age)*(1.0-smoothstep(0.65,2.4,pulse_age))
	glow.modulate.a = strength
	glow.scale = Vector3.ONE * lerpf(0.75, 1.18, smoothstep(0.0, 2.4, pulse_age))
	light.light_energy = strength*2.6
	var p := home.to_local(_flaki.position)
	var near_hermit := p.z>2.2 and absf(p.x)<3 and _flaki.position.distance_to(hermit.global_position)<3.7
	if near_hermit and not answered:
		if delay < 0:
			caption.text = "Отшельник затаился в тени грота. Позовите его голосом (V)!"
	elif answered and near_hermit:
		found = true
		reply.global_position = hermit.global_position
		light.global_position = hermit.global_position+Vector3.UP
		glow.global_position = home.to_global(Vector3(0,-10.8,-1.85))
		light.light_energy = 1.1
		glow.modulate.a = 0.25
		reply.play()
		caption.text = "Отшельник протянул щупальце навстречу. Теперь вы знакомы!\nВозвращаемся в бухту."
		preload("res://scripts/campaign_progress.gd").save_flags(get_tree(),true,true,true,true,true)
		get_tree().create_timer(4.0,false).timeout.connect(_return_home)

func _return_home() -> void:
	get_tree().set_meta("return_to_hub",true)
	get_tree().set_meta("flaki_auto_start",true)
	get_tree().change_scene_to_file("res://scenes/main.tscn")

func _on_pause_changed(paused: bool) -> void:
	super._on_pause_changed(paused)
	_hud_canvas.hide()
	if is_instance_valid(caption): caption.visible = not paused
