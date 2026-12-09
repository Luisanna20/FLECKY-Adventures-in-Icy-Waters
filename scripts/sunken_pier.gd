extends "res://scripts/main.gd"

const SALVAGE = preload("res://scripts/pier_salvage.gd")
const STATIONS := [Vector2(-19, -4), Vector2(-30, -14), Vector2(-19, -24)]
var pieces: Array[Node3D] = []
var guards: Array[AmbientCrab] = []
var tags: Array[Label3D] = []
var floe: Node3D
var cargo: Node3D
var held := -1
var delivered := 0
var caption: Label

func _ready() -> void:
	get_tree().set_meta("flaki_auto_start", true)
	super._ready()
	_shark_manager.end_demo()
	_hud_canvas.hide()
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
	var stone := _underwater_material(Color(0.21, 0.29, 0.30), 0.9, 0.24)
	stone.set_shader_parameter("terrain_blend", true)
	_coast.build(bay, stone, stone)
	# Leave each salvage site accessible even where the shared terrain seeded a boulder.
	for child in bay.find_children("CoastalBoulder_*", "StaticBody3D", true, false):
		for site: Vector2 in STATIONS:
			if Vector2(child.global_position.x, child.global_position.z).distance_to(site) < 5.5:
				child.get_parent().remove_child(child)
				child.free()
				break
	var snow := _snow_material()
	preload("res://scripts/glacier_boundary.gd").build(bay, _ice_cliff_material(), snow)
	var ice := ShaderMaterial.new()
	ice.shader = FLOE_ICE_SHADER
	ice.set_shader_parameter("frost_normal", SNOW_NORMAL)
	_create_ice_floe(bay, "IceFloe_00", Vector3(-12, 0.15, 5), 4.8, 0.9, snow, ice, 0, 1)
	floe = bay.get_node("IceFloe_00")
	cargo = Node3D.new()
	floe.add_child(cargo)
	cargo.position.y = floe.get_meta("ice_profile").top_height(0,0)
	_label_at(cargo, "СБОР НАХОДОК", Vector3.UP*2.3)
	var wood := _material(Color(0.26, 0.20, 0.14), 0.94)
	var worn := _material(Color(0.36, 0.30, 0.21), 0.91)
	for row in 4:
		var z := -3.0-row*7.0
		for x in [-26.0, -22.0]:
			var floor_y: float = _coast.height_at(x, z)
			var height := 6.4-row*0.7
			_create_box_body(bay, "Pile_%d_%d" % [row,int(x)], Vector3(x,floor_y+height/2-0.3,z),Vector3(0.51,height,0.56), wood, row*0.05)
		if row < 3:
			for side in [-1.0, 1.0]:
				var beam_x: float = -24.0 + side * 1.65
				var here: float = _coast.height_at(-24,z)+2.80-row*0.4
				var next: float = _coast.height_at(-24,z-7)+2.80-(row+1)*0.4
				var beam_name := "Stringer_%d_%d" % [row,int(side)]
				_create_box_body(bay,beam_name,Vector3(beam_x,(here+next)*0.5,z-3.5),Vector3(0.32,0.36,Vector2(7,next-here).length()),wood,0.0)
				bay.get_node(NodePath(beam_name)).rotation.x = atan2(next-here,7)
		var deck_y: float = _coast.height_at(-24,z)+3.2-row*0.4
		_create_box_body(bay,"Beam_%d"%row,Vector3(-24,deck_y-0.2,z),Vector3(4.9,0.38,0.5),wood,0.04*row)
		for j in 4:
			var z_plank := z + (j-1.5)*0.60
			_create_box_body(bay,"Plank_%d_%d"%[row,j],Vector3(-24,deck_y+j*0.05,z_plank),Vector3(4.6-j*0.25,0.14,0.53),worn if j%2 else wood,0.04*j)
	_build_water_reflections(bay)
	_create_water_surface(bay)

func _build_fish() -> void:
	_fish_manager = FishManager.new()
	add_child(_fish_manager)

func _build_ambient_life() -> void:
	for i in STATIONS.size():
		var site: Vector2 = STATIONS[i]
		var floor_y: float = _coast.height_at(site.x,site.y)
		var item := SALVAGE.make(i)
		add_child(item)
		item.position = Vector3(site.x,floor_y+0.15,site.y)
		pieces.append(item)
		tags.append(_label_at(item,SALVAGE.NAMES[i],Vector3.UP*1.1))
		var crab := AmbientCrab.new()
		add_child(crab)
		var center := item.position + Vector3(0,0.57,-1.1)
		crab.configure([center-Vector3.RIGHT,center+Vector3.RIGHT],0.44,_flaki,_coast.height_at)
		crab.dance_started.connect(_on_crab_danced_for_achievement)
		_flaki.voice_played.connect(crab.on_flaki_voice)
		guards.append(crab)

func _label_at(parent: Node3D, title: String, offset: Vector3) -> Label3D:
	var tag := Label3D.new()
	tag.text = title
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.position = offset
	tag.font_size = 40
	parent.add_child(tag)
	return tag

func _process(delta: float) -> void:
	super._process(delta)
	if not is_instance_valid(caption) or delivered == pieces.size(): return
	var hint := "Нырните к старому причалу. Там крабы сторожат вещи штаба."
	if held >= 0:
		hint = "%s в зубах! Поднимитесь на льдину (F)." % SALVAGE.NAMES[held]
		if _flaki.is_on_ice():
			var item := pieces[held]
			item.reparent(cargo, false)
			item.scale = Vector3.ONE
			item.position = Vector3((held-1)*1.05,0.08,0)
			delivered += 1
			held = -1
			hint = "Доставлено! F — снова в воду."
			if delivered == pieces.size():
				preload("res://scripts/campaign_progress.gd").save_flags(get_tree(),true,true,true,true)
				caption.text = "Все три вещи на льдине! Везём находки в штаб."
				get_tree().create_timer(2.5,false).timeout.connect(_return_home)
				return
	elif _flaki.is_on_ice():
		hint = "F — в воду. Ищите три находки у свай затонувшего причала."
	else:
		var nearest_index := -1
		var nearest_distance := INF
		for i in pieces.size():
			if pieces[i].get_parent() == cargo: continue
			var guard_dist := guards[i].position.distance_to(_flaki.position)
			if guard_dist > AmbientCrab.VOICE_DANCE_RADIUS: continue
			var item_dist := pieces[i].position.distance_to(_flaki.position)
			if item_dist < nearest_distance:
				nearest_distance = item_dist
				nearest_index = i
		if nearest_index >= 0:
			var i := nearest_index
			hint = "%s под охраной. V — спеть крабу." % SALVAGE.NAMES[i]
			if guards[i].is_dancing():
				hint = "Краб отплясывает! Подплывите к находке."
				if nearest_distance < 2.65:
					hint = "E — взять в зубы: %s" % SALVAGE.NAMES[i]
					if Input.is_action_just_pressed("catch_fish"):
						held = i
						_flaki.play_catch_animation()
						tags[i].hide()
						pieces[i].reparent(_flaki._head_root,false)
						pieces[i].position = Vector3(0,-0.37,-0.36)
						pieces[i].scale = Vector3.ONE*0.68
	caption.text = "ТАНЦУЙ, КЛЕШНЯ!   •   На льдине %d / 3\n%s" % [delivered,hint]

func _return_home() -> void:
	get_tree().set_meta("return_to_hub",true)
	get_tree().set_meta("flaki_auto_start",true)
	get_tree().change_scene_to_file("res://scenes/main.tscn")

func _on_pause_changed(paused: bool) -> void:
	super._on_pause_changed(paused)
	_hud_canvas.hide()
	if is_instance_valid(caption): caption.visible = not paused
