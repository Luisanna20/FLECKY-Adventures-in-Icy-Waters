extends FishManager
## Keep the caught fish in the mouth, then throw the same model as bait.
signal bait_landed(position: Vector3)
const FLIGHT_DURATION := 0.85
const THROW_DISTANCE := 18.0
var held_fish: BayFish
var bait_fish: BayFish
var bait_position := Vector3.ZERO
var bait_serial := 0
var airborne := false
var flight_time := 0.0
var flight_start := Vector3.ZERO
var floating_time := 0.0
var aim_position := Vector3.ZERO
var aim_valid := false
var aim_safe := false
var route_clearance_check: Callable
var throw_allowed: Callable
var aim_marker: MeshInstance3D
var flight_dots: MultiMeshInstance3D
var feedback := ""
var feedback_remaining := 0.0

func configure(target_player: FlakiController) -> void:
	_school_centers=[Vector3(-16,-2.0,-18),Vector3(-4,-2.4,1),Vector3(9,-2.0,21)]
	super.configure(target_player)
	_build_aim_marker()

func _spawn_fish(school_index: int, fish_index: int) -> void:
	var center := _school_centers[school_index]
	var fish: BayFish = preload("res://scripts/rescue_roaming_fish.gd").new()
	fish.name="BaitFish_%d_%d" % [school_index,fish_index]
	add_child(fish)
	fish.global_position=center+Vector3(_random.randf_range(-12,12),_random.randf_range(-0.8,0.4),_random.randf_range(-10,10))
	fish.configure(center,player,93000+school_index*1000+fish_index,Color.WHITE,school_index)
	fish.roam_radius=100.0
	fish.cruise_speed=_random.randf_range(1.0,1.5)
	fish.flee_distance=3.3
	fish.flee_speed=3.5

func _process(delta: float) -> void:
	feedback_remaining=maxf(feedback_remaining-delta,0)
	if feedback_remaining<=0: feedback=""
	if is_instance_valid(held_fish):
		if player.is_on_ice():
			var active_camera := get_viewport().get_camera_3d()
			if is_instance_valid(active_camera):
				var view_forward := -active_camera.global_basis.z
				if Vector2(view_forward.x,view_forward.z).length()>0.1:
					player.rotation.y=lerp_angle(player.rotation.y,atan2(-view_forward.x,-view_forward.z),minf(delta*7,1.0))
		held_fish._visual_root.rotation.z=sin(Time.get_ticks_msec()*0.014)*0.10
		_update_aim()
	else:
		aim_marker.hide()
		flight_dots.hide()
		if Input.is_action_just_pressed("catch_fish"): attempt_catch()
	if not is_instance_valid(bait_fish): return
	if airborne:
		flight_time=minf(flight_time+delta,FLIGHT_DURATION)
		var t := flight_time/FLIGHT_DURATION
		bait_fish.global_position=flight_point(flight_start,bait_position,t)
		bait_fish.rotation.z+=delta*3
		if t>=1:
			airborne=false
			floating_time=0
			bait_fish.global_position=bait_position
			bait_landed.emit(bait_position)
	else:
		floating_time+=delta
		bait_fish.global_position=bait_position+Vector3.UP*(sin(floating_time*3)*0.05-0.25)
		if floating_time>45: consume_bait()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("throw_bait") and not event.is_echo():
		if event is InputEventMouseButton and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		attempt_throw()
		get_viewport().set_input_as_handled()

func attempt_catch() -> bool:
	if is_instance_valid(held_fish) or not player.is_swimming(): return false
	var fish := _find_catch_candidate()
	if not is_instance_valid(fish): return false
	var ray := PhysicsRayQueryParameters3D.create(player._head_root.global_position,fish.global_position,1,[player.get_rid()])
	if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): return false
	fish._caught=true
	fish.set_physics_process(false)
	fish.collision_mask=0
	fish.remove_from_group("catchable_fish")
	fish.reparent(player._head_root)
	fish.position=Vector3(0,-0.16,-0.62)
	fish.rotation=Vector3(0,PI*0.5,0)
	fish.scale=Vector3.ONE*0.68
	held_fish=fish
	player.play_catch_animation()
	_play_catch_sound(player.global_position)
	get_tree().create_timer(2.5).timeout.connect(_respawn_after_catch)
	return true

func attempt_throw() -> bool:
	if not is_instance_valid(held_fish): return false
	if throw_allowed.is_valid() and not throw_allowed.call():
		_notify("Малыш сейчас плывёт — дождитесь его на льдине.")
		return false
	if is_instance_valid(bait_fish):
		_notify("Одна приманка уже в воде — дождитесь акулы.")
		return false
	_update_aim()
	if not aim_valid:
		_notify("Поднимитесь к поверхности и прицельтесь в открытую воду.")
		return false
	bait_fish=held_fish
	held_fish=null
	flight_start=bait_fish.global_position
	bait_fish.reparent(self)
	bait_fish.global_position=flight_start
	bait_fish.rotation=Vector3.ZERO
	bait_position=aim_position
	bait_serial+=1
	flight_time=0
	airborne=true
	player.play_catch_animation()
	aim_marker.hide()
	flight_dots.hide()
	return true

func consume_bait() -> void:
	if is_instance_valid(bait_fish): bait_fish.queue_free()
	bait_fish=null
	airborne=false

func has_floating_bait() -> bool:
	return is_instance_valid(bait_fish) and not airborne

func prompt() -> String:
	if not feedback.is_empty(): return feedback
	if is_instance_valid(held_fish):
		return "Рыба в зубах • ЛКМ / Q — бросить. " + ("Метка у переправы — цельтесь дальше в сторону!" if not aim_safe else "Зелёная метка — место приманки")
	if is_instance_valid(_find_catch_candidate()): return "E — схватить рыбу зубами"
	return "E — схватить проплывающую рыбу • ЛКМ / Q — бросить перед собой"

func _notify(message: String) -> void:
	feedback=message
	feedback_remaining=2.8

func _update_aim() -> void:
	var forward := -player.global_basis.z
	forward.y=0
	forward=forward.normalized()
	aim_position=player.global_position+forward*THROW_DISTANCE
	aim_position.y=0.04
	var ray := PhysicsRayQueryParameters3D.create(aim_position+Vector3.UP*12,aim_position-Vector3.UP*0.06,1,[player.get_rid()])
	aim_valid=player.global_position.y> -1.4 and not player.is_transitioning() and Vector2(aim_position.x,aim_position.z).length()<59 and get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	aim_safe=aim_valid and (not route_clearance_check.is_valid() or route_clearance_check.call(aim_position))
	aim_marker.global_position=aim_position
	aim_marker.visible=true
	flight_dots.visible=aim_valid
	for index in 12:
		var point := flight_point(held_fish.global_position,aim_position,float(index+1)/13)
		flight_dots.multimesh.set_instance_transform(index,Transform3D(Basis.IDENTITY,point))
	aim_marker.material_override.albedo_color=Color(0.4,1,0.75,0.7) if aim_safe else Color(1,0.4,0.2,0.7)

static func flight_point(start: Vector3, finish: Vector3, t: float) -> Vector3:
	return start.lerp(finish,t)+Vector3.UP*sin(t*PI)*3

func _build_aim_marker() -> void:
	aim_marker=MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius=0.52
	ring.outer_radius=0.68
	ring.rings=24
	ring.ring_segments=8
	aim_marker.mesh=ring
	var material := StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color=Color(0.4,1,0.75,0.7)
	aim_marker.material_override=material
	aim_marker.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(aim_marker)
	aim_marker.hide()
	flight_dots=MultiMeshInstance3D.new()
	var dot := SphereMesh.new()
	dot.radius=0.065
	dot.height=0.13
	dot.radial_segments=8
	dot.rings=4
	flight_dots.multimesh=MultiMesh.new()
	flight_dots.multimesh.transform_format=MultiMesh.TRANSFORM_3D
	flight_dots.multimesh.mesh=dot
	flight_dots.multimesh.instance_count=12
	flight_dots.material_override=material.duplicate()
	flight_dots.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flight_dots)
	flight_dots.hide()
