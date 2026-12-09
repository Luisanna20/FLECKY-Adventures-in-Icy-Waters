extends "res://scripts/main.gd"
## Three checkpointed crossings: carry a fish, lure the shark away, call the pup.
const RESCUE_ROUTE := [Vector3(-18,0.2,-25),Vector3(-9,0.18,-7),Vector3(4,0.2,10),Vector3(18,0.2,29)]
const FLOE_RADII := [3.7,3.0,3.3,5.8]
const FEEDING_DURATION := 14.0
const ROUTE_CLEARANCE := 9.0
var hunter: BayShark
var baby: FlakiController
var bait: FishManager
var route_floes: Array[Node3D]=[]
var rescue_step := 0
var shark_state := "patrol"
var feeding_remaining := 0.0
var feeding_anchor := Vector3.ZERO
var feeding_serial := 0
var used_bait_serial := 0
var patrol_time := 0.0
var bite_time := 0.0
var crossing := false
var crossing_time := 0.0
var crossing_duration := 0.0
var crossing_points: Array[Vector3]=[]
var finished := false
var found_pup := false
var feedback := ""
var feedback_remaining := 0.0
var status: Label
var pup_marker: RescueMarker
var shark_marker: RescueMarker
var destination_marker: RescueMarker
var mission_layer: CanvasLayer
var player_hearts := 3
var player_invulnerable := 0.0
var threat_time := 0.0
var recovery_time := 0.0
var attack_target := Vector3.ZERO
var attack_direction := Vector3.FORWARD
var returning_home := false

class RescueMarker extends Node3D:
	var text := ""
	var modulate := Color.WHITE
	var layer: CanvasLayer
	var caption: Label
	var edge_hint := false
	func _ready() -> void:
		layer = CanvasLayer.new()
		layer.layer=19
		add_child(layer)
		caption=Label.new()
		caption.mouse_filter=Control.MOUSE_FILTER_IGNORE
		caption.add_theme_font_size_override("font_size",17)
		caption.add_theme_constant_override("outline_size",5)
		caption.add_theme_color_override("font_outline_color",Color(0.01,0.04,0.06))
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
		caption.visible=is_visible_in_tree() and not text.is_empty() and (edge_hint or not behind)
		if not caption.visible: return
		caption.text=text
		caption.modulate=modulate
		caption.size=caption.get_minimum_size()
		caption.position=camera.unproject_position(global_position)-Vector2(caption.size.x*0.5,caption.size.y)
		var viewport_size := get_viewport().get_visible_rect().size
		if edge_hint and (behind or not Rect2(Vector2.ZERO,viewport_size).encloses(Rect2(caption.position,caption.size))):
			var local := camera.global_basis.inverse()*(global_position-camera.global_position)
			var bearing := Vector2(local.x,local.z).normalized()
			if bearing.length_squared()<0.01: bearing=Vector2.DOWN
			caption.text=("↓ " if absf(bearing.y)>absf(bearing.x) and bearing.y>0 else ("↑ " if absf(bearing.y)>absf(bearing.x) else ("← " if bearing.x<0 else "→ ")))+text
			caption.size=caption.get_minimum_size()
			var half := viewport_size*0.5
			var room := half-caption.size*0.5-Vector2(16,20)
			var distance := minf(room.x/maxf(absf(bearing.x),0.001),room.y/maxf(absf(bearing.y),0.001))
			caption.position=half+bearing*distance-caption.size*0.5

func _ready() -> void:
	get_tree().set_meta("flaki_auto_start",true)
	super._ready()
	_shark_manager.end_demo()
	_hud_canvas.hide()
	_add_key_action("throw_bait",KEY_Q)
	var click := InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	if not InputMap.action_has_event("throw_bait",click): InputMap.action_add_event("throw_bait",click)
	hunter=BayShark.new()
	add_child(hunter)
	hunter.configure()
	hunter.position=_patrol_position()
	hunter.visible=true
	shark_marker=_label("АКУЛА",Vector3(0,2,0),hunter)
	shark_marker.edge_hint=true
	baby=FLAKI_SCENE.instantiate()
	add_child(baby)
	baby.remove_from_group("player")
	baby.scale=Vector3.ONE*0.45
	_rest_pup()
	pup_marker=_label("ТЮЛЕНЁНОК",Vector3(0,2.5,0),baby)
	destination_marker=_label("СЛЕДУЮЩАЯ ЛЬДИНА • V",Vector3.ZERO,self)
	destination_marker.global_position=RESCUE_ROUTE[1]+Vector3.UP*2
	_flaki.voice_played.connect(_on_rescue_call)
	_build_mission_hud()

func _build_fish() -> void:
	bait=preload("res://scripts/rescue_bait.gd").new()
	_fish_manager=bait
	add_child(bait)
	bait.configure(_flaki)
	bait.route_clearance_check=_bait_target_clear
	bait.throw_allowed=func(): return not crossing and not finished

func _build_bay() -> void:
	var bay := Node3D.new()
	bay.name="ExpandedIcyBay"
	add_child(bay)
	var ground := _underwater_material(Color(0.18,0.28,0.29),0.9,0.24)
	ground.set_shader_parameter("terrain_blend",true)
	_coast.build(bay,ground,ground)
	var snow := _snow_material()
	preload("res://scripts/glacier_boundary.gd").build(bay,_ice_cliff_material(),snow)
	var ice := ShaderMaterial.new()
	ice.shader=FLOE_ICE_SHADER
	ice.set_shader_parameter("frost_normal",SNOW_NORMAL)
	for index in RESCUE_ROUTE.size():
		var node_name := "IceFloe_00" if index==3 else "RescueFloe_%02d" % index
		_create_ice_floe(bay,node_name,RESCUE_ROUTE[index],FLOE_RADII[index],0.9,snow,ice,0.0,index)
		route_floes.append(bay.get_node(NodePath(node_name)))
	_build_water_reflections(bay)
	_create_water_surface(bay)

func _build_ambient_life() -> void:
	pass

func _process(delta: float) -> void:
	super._process(delta)
	if not is_instance_valid(hunter): return
	feedback_remaining=maxf(feedback_remaining-delta,0)
	if feedback_remaining<=0: feedback=""
	if not found_pup and _flaki.global_position.distance_to(baby.global_position)<19:
		found_pup=true
		_notify("Малыш боится акулы. Отвлеките её рыбой, затем позовите с соседней льдины.",6)
	_update_shark(delta)
	_update_crossing(delta)
	if not crossing:
		baby._animate_ice_pose(delta)
		baby._animate_face(delta)
	_update_mission_hud()

func _update_shark(delta: float) -> void:
	patrol_time+=delta
	player_invulnerable=maxf(player_invulnerable-delta,0)
	recovery_time=maxf(recovery_time-delta,0)
	if finished:
		hunter.swim_towards(Vector3(43,-0.8,-31),4,delta)
		shark_marker.text=""
		return
	if bait.has_floating_bait():
		shark_state="chasing_bait"
		feeding_remaining=0
		hunter.swim_towards(bait.bait_position+Vector3.DOWN*0.8,7.5,delta)
		if hunter.global_position.distance_to(bait.bait_position)<1.8:
			feeding_anchor=bait.bait_position
			feeding_serial=bait.bait_serial
			bait.consume_bait()
			shark_state="feeding"
			feeding_remaining=FEEDING_DURATION
			hunter.stop_swimming()
			hunter.play_bite()
			bite_time=1.5
	elif feeding_remaining>0:
		shark_state="feeding"
		feeding_remaining=maxf(feeding_remaining-delta,0)
		bite_time-=delta
		hunter.swim_towards(feeding_anchor+Vector3(sin(patrol_time)*0.7,-0.8,cos(patrol_time)*0.7),0.9,delta)
		if bite_time<=0:
			hunter.play_bite()
			bite_time=1.5
	else:
		_update_shark_threat(delta)
	var radial := Vector2(hunter.position.x,hunter.position.z)
	if radial.length()>59:
		radial=radial.normalized()*59
		hunter.position.x=radial.x
		hunter.position.z=radial.y
	var action := "ОХРАНЯЕТ ПРОЛИВ"
	match shark_state:
		"feeding": action="ЕСТ РЫБУ • %d с" % ceili(feeding_remaining)
		"chasing_bait": action="ПЛЫВЁТ ЗА ПРИМАНКОЙ"
		"warning": action="ЗАМЕТИЛА ФЛЭКИ!"
		"pursuit": action="ПРЕСЛЕДУЕТ!"
		"windup": action="ГОТОВИТСЯ К РЫВКУ!"
		"charge": action="РЫВОК!"
		"retreat": action="ОТХОДИТ"
	shark_marker.text="АКУЛА • "+action
	shark_marker.modulate=Color(0.6,1,0.8) if feeding_remaining>0 else (Color(1,0.4,0.25) if shark_state in ["pursuit","windup","charge"] else Color(1,0.78,0.4))
	_danger_active=shark_state in ["warning","pursuit","windup","charge"]

func _update_shark_threat(delta: float) -> void:
	var distance := hunter.position.distance_to(_flaki.position)
	if _flaki.is_safe_from_shark() or _flaki.is_transitioning():
		shark_state="patrol"
		threat_time=0
		hunter.swim_towards(_patrol_position(),3.0,delta)
		return
	if recovery_time>0:
		shark_state="retreat"
		var away := hunter.position-_flaki.position
		away.y=0
		if away.length_squared()<0.01: away=Vector3.RIGHT
		hunter.swim_towards(_flaki.position+away.normalized()*10+Vector3.DOWN*0.5,3.5,delta)
		return
	if shark_state not in ["warning","pursuit","windup","charge"]:
		shark_state="patrol"
		hunter.swim_towards(_patrol_position(),3.5,delta)
		if distance<16:
			shark_state="warning"
			threat_time=2.4
		return
	threat_time-=delta
	if distance>29:
		shark_state="patrol"
		recovery_time=3.0
		return
	match shark_state:
		"warning":
			hunter.swim_towards(_flaki.position,1.3,delta)
			if threat_time<=0:
				shark_state="pursuit"
				threat_time=9.0
		"pursuit":
			var point := _flaki.position
			point.y=minf(point.y,-0.8)
			hunter.swim_towards(point,6.0,delta)
			if distance<4.2:
				shark_state="windup"
				threat_time=0.9
				attack_target=_flaki.position
				hunter.stop_swimming()
			elif threat_time<=0:
				recovery_time=3.0
		"windup":
			if threat_time<=0:
				attack_direction=(attack_target-hunter.position).normalized()
				shark_state="charge"
				threat_time=1.2
		"charge":
			var old := hunter.position
			hunter.swim_towards(hunter.position+attack_direction*15,9.0,delta)
			var nearest := Geometry3D.get_closest_point_to_segment(_flaki.position,old,hunter.position)
			var ray := PhysicsRayQueryParameters3D.create(old,_flaki.position,1,[_flaki.get_rid()])
			if nearest.distance_to(_flaki.position)<1.7 and player_invulnerable<=0 and get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				_bite_rescuer()
			if threat_time<=0: recovery_time=3.0

func _bite_rescuer() -> void:
	if _flaki.is_safe_from_shark() or _flaki.is_transitioning() or player_invulnerable>0: return
	player_hearts-=1
	player_invulnerable=5.5
	recovery_time=3.0
	shark_state="retreat"
	hunter.play_bite()
	_on_player_bitten()
	_notify("Акула укусила! Отвлеките её рыбой или выходите на льдину.")
	if player_hearts<=0:
		player_hearts=3
		var zone: IceExitZone=route_floes[rescue_step].get_node("ClimbZone_00")
		_flaki.respawn_on_ice(zone.get_landing_position(),zone)
		_notify("Снова на безопасной льдине. Этапы спасения сохранены.",4.5)

func _patrol_position() -> Vector3:
	var a: Vector3=RESCUE_ROUTE[rescue_step]
	var b: Vector3=RESCUE_ROUTE[mini(rescue_step+1,3)]
	var direction := (b-a).normalized()
	var side := Vector3(direction.z,0,-direction.x)
	var point := a.lerp(b,0.5)+side*(sin(patrol_time*0.65)*4)+direction*cos(patrol_time*0.45)*3
	point.y=-0.8
	return point

func _on_rescue_call(_position: Vector3) -> void:
	if finished or crossing: return
	if is_instance_valid(bait.held_fish):
		_notify("Сначала бросьте рыбу — рот занят.")
		return
	var next: Vector3=RESCUE_ROUTE[rescue_step+1]
	var flat := Vector2(_flaki.position.x-next.x,_flaki.position.z-next.z)
	if flat.length()>FLOE_RADII[rescue_step+1]+3 or _flaki.position.y< -1.2:
		_notify("Позовите малыша у следующей льдины, рядом с поверхностью.")
		return
	if feeding_serial<=used_bait_serial or shark_state!="feeding":
		_notify("Малыш боится: сначала отвлеките акулу новой рыбой.")
		return
	if not _route_is_clear():
		_notify("Акула ест слишком близко к переправе. Следующую рыбку бросьте дальше в сторону.")
		return
	_prepare_crossing()
	if feeding_remaining<crossing_duration+1:
		_notify("Акула скоро вернётся. Приготовьте новую приманку.")
		return
	used_bait_serial=feeding_serial
	crossing=true
	crossing_time=0
	found_pup=true
	baby._movement_mode=FlakiController.MovementMode.SWIMMING
	baby.rotation.y=atan2(-(next.x-baby.position.x),-(next.z-baby.position.z))
	pup_marker.text="ПЛЫВУ К ТЕБЕ!"
	_notify("Малыш решился! Он плывёт на ваш голос.")

func _route_is_clear() -> bool:
	return _bait_target_clear(hunter.position,ROUTE_CLEARANCE)

func _bait_target_clear(point: Vector3, clearance: float=10.0) -> bool:
	var a: Vector3=RESCUE_ROUTE[rescue_step]
	var b: Vector3=RESCUE_ROUTE[mini(rescue_step+1,3)]
	var nearest := Geometry2D.get_closest_point_to_segment(Vector2(point.x,point.z),Vector2(a.x,a.z),Vector2(b.x,b.z))
	return nearest.distance_to(Vector2(point.x,point.z))>=clearance

func _prepare_crossing() -> void:
	var a := _pup_landing(rescue_step)
	var b := _pup_landing(rescue_step+1)
	var direction := (b-a).normalized()
	direction.y=0
	direction=direction.normalized()
	var water_a: Vector3=RESCUE_ROUTE[rescue_step]+direction*(FLOE_RADII[rescue_step]+0.8)
	var water_b: Vector3=RESCUE_ROUTE[rescue_step+1]-direction*(FLOE_RADII[rescue_step+1]+0.8)
	water_a.y=-0.21
	water_b.y=-0.21
	crossing_points=[a,water_a,water_b,b]
	crossing_duration=1.6+water_a.distance_to(water_b)/3.2

func _update_crossing(delta: float) -> void:
	if not crossing: return
	if feeding_remaining<=0 or hunter.position.distance_to(baby.position)<4:
		crossing=false
		_rest_pup()
		pup_marker.text="БОЮСЬ…"
		_notify("Акула вернулась. Малыш спрятался на последней безопасной льдине.",4)
		return
	crossing_time=minf(crossing_time+delta,crossing_duration)
	var swim_end := crossing_duration-0.8
	if crossing_time<0.8:
		var t := crossing_time/0.8
		baby.position=crossing_points[0].lerp(crossing_points[1],t)+Vector3.UP*sin(t*PI)*0.45
	elif crossing_time<swim_end:
		baby.position=crossing_points[1].lerp(crossing_points[2],(crossing_time-0.8)/(swim_end-0.8))
	else:
		var t := (crossing_time-swim_end)/0.8
		baby.position=crossing_points[2].lerp(crossing_points[3],t)+Vector3.UP*sin(t*PI)*0.45
	baby._movement_strength=0.8
	baby._animate_body(delta,0)
	if crossing_time>=crossing_duration:
		crossing=false
		rescue_step+=1
		_rest_pup()
		pup_marker.text="Я ЗДЕСЬ!" if rescue_step<3 else "СПАСИБО!"
		destination_marker.visible=rescue_step<3
		if rescue_step<3:
			destination_marker.global_position=RESCUE_ROUTE[rescue_step+1]+Vector3.UP*2
			_notify("Малыш в безопасности на этой льдине. Приготовьте новую рыбку.",4)
		else: _complete_rescue()

func _pup_landing(index: int) -> Vector3:
	var floe := route_floes[index]
	var profile = floe.get_meta("ice_profile")
	return floe.to_global(Vector3(0,profile.top_height(0,0)+0.23,0))

func _rest_pup() -> void:
	baby.begin_on_ice(_pup_landing(rescue_step),route_floes[rescue_step])
	baby.set_physics_process(false)

func _complete_rescue() -> void:
	finished=true
	get_tree().set_meta("rescue_completed",true)
	preload("res://scripts/campaign_progress.gd").save_flags(get_tree(),true,true)
	var return_tween := create_tween()
	return_tween.tween_interval(3.5)
	return_tween.tween_callback(_return_home)

func _notify(message: String, duration: float=3.5) -> void:
	feedback=message
	feedback_remaining=duration

func _label(message: String, point: Vector3, parent: Node3D) -> RescueMarker:
	var label := RescueMarker.new()
	label.text=message
	label.position=point
	parent.add_child(label)
	return label

func _build_mission_hud() -> void:
	mission_layer=CanvasLayer.new()
	mission_layer.layer=20
	add_child(mission_layer)
	var panel := PanelContainer.new()
	panel.position=Vector2(20,20)
	panel.custom_minimum_size=Vector2(500,0)
	var style := StyleBoxFlat.new()
	style.bg_color=Color(0.02,0.09,0.14,0.85)
	style.content_margin_left=14
	style.content_margin_right=14
	style.content_margin_top=10
	style.content_margin_bottom=10
	panel.add_theme_stylebox_override("panel",style)
	mission_layer.add_child(panel)
	var rows := VBoxContainer.new()
	panel.add_child(rows)
	status=Label.new()
	status.custom_minimum_size.x=470
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_font_size_override("font_size",17)
	rows.add_child(status)
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	status.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_update_mission_hud()

func _update_mission_hud() -> void:
	if finished:
		status.text="ЛЕДЯНАЯ ПЕРЕПРАВА • Тюленёнок спасён!\nВозвращаемся в бухту для свободного плавания…"
		return
	var state := "Найдите тюленёнка на дальней льдине."
	if found_pup:
		state="Малыш плывёт на голос…" if crossing else "Отвлеките акулу в сторону, затем позовите малыша со следующей льдины: V"
		if feeding_remaining>0 and not crossing:
			state=("Акула занята ещё %d с. " % ceili(feeding_remaining))+state
	if not feedback.is_empty(): state=feedback
	var interaction: String = "Дождитесь малыша на льдине." if crossing else bait.prompt()
	var threat := ""
	if shark_state in ["warning","pursuit","windup","charge"]: threat="\nАКУЛА РЯДОМ! Бросьте рыбу в сторону или укройтесь на льдине."
	status.text="ЛЕДЯНАЯ ПЕРЕПРАВА • Спасение: %d / 3 • Сердца: %d / 3\n%s\n%s%s\nF — льдина / вода" % [rescue_step,player_hearts,state,interaction,threat]

func _on_pause_changed(paused: bool) -> void:
	super._on_pause_changed(paused)
	_hud_canvas.hide()
	if is_instance_valid(mission_layer): mission_layer.visible=not paused
	for marker in [shark_marker, pup_marker, destination_marker]:
		if is_instance_valid(marker):
			marker.set_paused_hidden(paused)

func _return_home() -> void:
	if returning_home: return
	returning_home=true
	get_tree().set_meta("return_to_hub",true)
	get_tree().set_meta("flaki_auto_start",true)
	get_tree().change_scene_to_file("res://scenes/main.tscn")
