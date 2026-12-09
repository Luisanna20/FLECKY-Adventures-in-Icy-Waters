extends SceneTree
var mission: Node3D
var aim_camera: Camera3D
var capture_enabled := false

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	create_timer(100).timeout.connect(func(): push_error("RESCUE_TEST_TIMEOUT"); quit(2))
	capture_enabled="--capture-qa" in OS.get_cmdline_user_args()
	var game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene=game
	var ground: Mesh=game.get_node("ExpandedIcyBay/Seabed/SculptedSeabed").mesh
	for frame in 10: await physics_frame
	var hub=game.get_node("ExpeditionHub")
	hub._unlock()
	hub._resume()
	hub._open()
	assert(hub.panel.visible and Input.mouse_mode==Input.MOUSE_MODE_VISIBLE)
	if capture_enabled: await capture("map")
	hub._close()
	var started := Time.get_ticks_msec()
	hub._depart()
	await scene_changed
	print("BUILD_MS depart ",Time.get_ticks_msec()-started)
	mission=current_scene
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	root.size=Vector2i(1280,720)
	for frame in 15: await physics_frame
	assert(mission.get_node("ExpandedIcyBay/Seabed/SculptedSeabed").mesh==ground)
	assert(mission.rescue_step==0 and mission.route_floes.size()==4)
	assert(mission.find_children("*","Camera3D",true,false).size()==1)
	var positions := {}
	for fish in get_nodes_in_group("catchable_fish"): positions[fish]=fish.global_position
	for frame in 480: await physics_frame
	var travelled := 0
	for fish in positions:
		if fish.global_position.distance_to(positions[fish])>4: travelled+=1
	assert(travelled>=10,"Fish remain clustered or stationary: %d moved" % travelled)
	print("ROAMING_PASS ",travelled," fish travelled over 4m in 8s")
	for index in 72:
		var direction := Vector3(cos(TAU*index/72.0),0,sin(TAU*index/72.0))
		var ray := PhysicsRayQueryParameters3D.create(direction*52+Vector3(0,-3,0),direction*82+Vector3(0,-3,0),1)
		var hit: Dictionary=mission.get_world_3d().direct_space_state.intersect_ray(ray)
		assert(not hit.is_empty() and hit.collider.name=="MissionGlacier")
	mission._flaki.set_physics_process(false)
	mission._camera_rig.set_process(false)
	aim_camera=Camera3D.new()
	mission.add_child(aim_camera)
	# Approaching without bait triggers a telegraphed attack and contact damage.
	mission._flaki._movement_mode=FlakiController.MovementMode.SWIMMING
	mission._flaki.position=Vector3(-30,-0.48,-8)
	mission.hunter.position=mission._flaki.position+Vector3(0,-0.3,8)
	mission.hunter.stop_swimming()
	for frame in 420:
		if mission.player_hearts<3: break
		await physics_frame
	assert(mission.player_hearts==2,"Shark ignored an unbaited player")
	set_player_on_floe(1)
	mission.hunter.position=mission._flaki.position+Vector3(0,-1,1)
	for frame in 30: await physics_frame
	assert(mission.player_hearts==2,"Ice did not protect Flecky")
	print("SHARK_REACTION_PASS warning pursuit charge bite ice_safety")
	# Calls and waiting alone cannot advance the mission.
	await call_from(1)
	assert(not mission.crossing and mission.rescue_step==0)
	for frame in 30: await physics_frame
	assert(mission.rescue_step==0)
	await grab()
	assert(mission.bait.held_fish.get_parent()==mission._flaki._head_root)
	# A camera looking back at Flecky must not reverse the throw.
	for yaw in [0.0,PI*0.5,PI,-PI*0.5]:
		mission._flaki.position=Vector3(0,-0.48,0)
		mission._flaki.rotation.y=yaw
		var forward: Vector3=-mission._flaki.global_basis.z
		aim_camera.position=mission._flaki.position+forward*4+Vector3.UP*2
		aim_camera.look_at(mission._flaki.position)
		aim_camera.make_current()
		mission.bait._update_aim()
		var offset: Vector3=mission.bait.aim_position-mission._flaki.position
		offset.y=0
		assert(offset.normalized().dot(forward)>0.999 and absf(offset.length()-18)<0.01)
	print("FORWARD_THROW_PASS four_headings camera_reversed")
	if capture_enabled:
		var head: Vector3=mission._flaki._head_root.global_position
		aim_camera.position=head+Vector3(2.3,0.9,-2.6)
		aim_camera.look_at(head+Vector3(0,-0.05,-0.5))
		aim_camera.make_current()
		await capture("held_fish")
	# Casting onto a floe is rejected without consuming the fish.
	set_player_on_floe(1)
	mission._flaki.position=mission.RESCUE_ROUTE[1]+Vector3(0,-0.68,18)
	mission._flaki._movement_mode=FlakiController.MovementMode.SWIMMING
	aim_at(mission.RESCUE_ROUTE[1])
	mission.bait._update_aim()
	assert(not mission.bait.aim_valid)
	await press("throw_bait")
	assert(is_instance_valid(mission.bait.held_fish) and not is_instance_valid(mission.bait.bait_fish))
	# A fish beside the swimming route attracts the shark but does not make it safe.
	mission._flaki.position=mission.RESCUE_ROUTE[1]+Vector3(6,-0.68,0)
	var midpoint: Vector3=mission.RESCUE_ROUTE[0].lerp(mission.RESCUE_ROUTE[1],0.5)
	await throw_to(midpoint)
	await wait_for_feeding()
	await call_from(1)
	assert(not mission.crossing and "близко" in mission.feedback)
	mission.feeding_remaining=0
	for frame in 2: await process_frame
	# Each crossing requires a different, physically caught and thrown fish.
	for step in 3:
		await prepare_good_bait(step)
		await call_from(step+1)
		assert(mission.crossing,"Pup did not start leg %d: %s" % [step,mission.feedback])
		if step==1:
			for frame in 15: await physics_frame
			mission.feeding_remaining=0
			for frame in 2: await process_frame
			assert(not mission.crossing and mission.rescue_step==1)
			assert(mission.baby.position.distance_to(mission._pup_landing(1))<0.05)
			await prepare_good_bait(step)
			await call_from(step+1)
			assert(mission.crossing)
		if capture_enabled and step==0:
			for frame in 80: await physics_frame
			assert(root.get_camera_3d()==mission._camera_rig._camera,"Crossing changed camera")
			await capture("crossing")
		for frame in 500:
			if not mission.crossing: break
			await physics_frame
		assert(mission.rescue_step==step+1,"Crossing failed: %s" % mission.feedback)
		if step==0:
			mission.player_hearts=1
			mission.player_invulnerable=0
			mission._flaki._movement_mode=FlakiController.MovementMode.SWIMMING
			mission._bite_rescuer()
			assert(mission.rescue_step==1 and mission.player_hearts==3 and mission._flaki.is_on_ice())
			assert(mission._flaki.position.distance_to(mission.baby.position)>1.0)
		if step<2:
			await call_from(step+2)
			assert(not mission.crossing,"One bait advanced more than one leg")
	assert(mission.finished)
	if capture_enabled: await capture("rescued")
	started=Time.get_ticks_msec()
	mission._return_home()
	await scene_changed
	print("BUILD_MS return ",Time.get_ticks_msec()-started)
	for frame in 15: await physics_frame
	assert(current_scene._free_roam_active)
	assert(current_scene.get_node("ExpeditionHub").rescued)
	assert(not current_scene._fish_manager.is_in_group("rescue_bait"))
	print("EXPEDITION_PASS actual_catch mouth throw_arc shark_feeding unsafe_bait_rejected three_crossings checkpoint no_bait_reuse hub_return")
	current_scene.queue_free()
	for frame in 3: await process_frame
	quit()

func grab() -> void:
	var fish: BayFish=get_first_node_in_group("catchable_fish")
	assert(is_instance_valid(fish))
	fish.set_physics_process(false)
	mission._flaki._movement_mode=FlakiController.MovementMode.SWIMMING
	mission._flaki.position=fish.position+Vector3(0,0,2)
	mission._flaki.rotation=Vector3.ZERO
	mission._flaki.velocity=Vector3.ZERO
	await press("catch_fish")
	assert(is_instance_valid(mission.bait.held_fish),"Could not grab actual fish")

func set_player_on_floe(index: int) -> void:
	var point: Vector3=mission._pup_landing(index)+Vector3(0,0.3,0)
	mission._flaki.begin_on_ice(point,mission.route_floes[index])
	mission._flaki.set_physics_process(false)

func aim_at(point: Vector3) -> void:
	mission._camera_rig.set_process(false)
	mission._camera_rig.set_process_unhandled_input(false)
	var direction: Vector3=point-mission._flaki.position
	direction.y=0
	direction=direction.normalized()
	mission._flaki.rotation.y=atan2(-direction.x,-direction.z)
	aim_camera.position=mission._flaki.position-direction*4+Vector3.UP*3
	aim_camera.look_at(Vector3(point.x,0.04,point.z))
	aim_camera.make_current()
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func throw_to(point: Vector3) -> void:
	aim_at(point)
	mission.bait._update_aim()
	assert(mission.bait.aim_valid,"Invalid test landing: %s" % mission.bait.aim_position)
	var expected: Vector3=mission.bait.aim_position
	await press("throw_bait")
	assert(mission.bait.airborne and not is_instance_valid(mission.bait.held_fish))
	for frame in 65:
		if not mission.bait.airborne: break
		await physics_frame
	assert(mission.bait.bait_position.distance_to(expected)<0.05)

func wait_for_feeding() -> void:
	for frame in 600:
		if mission.shark_state=="feeding" and mission.feeding_serial==mission.bait.bait_serial: return
		await physics_frame
	assert(false,"Shark failed to reach the thrown fish")

func prepare_good_bait(step: int) -> void:
	await grab()
	set_player_on_floe(step+1)
	var a: Vector3=mission.RESCUE_ROUTE[step]
	var b: Vector3=mission.RESCUE_ROUTE[step+1]
	var direction := (b-a).normalized()
	var target := a.lerp(b,0.5)+Vector3(direction.z,0,-direction.x)*17
	await throw_to(target)
	await wait_for_feeding()
	assert(mission._route_is_clear())
	var remaining: float=mission.feeding_remaining
	mission._game_menus.set_paused(true)
	await create_timer(0.12).timeout
	assert(mission.feeding_remaining==remaining)
	mission._game_menus.set_paused(false)
	assert(Input.mouse_mode==Input.MOUSE_MODE_CAPTURED and not mission._hud_canvas.visible)

func call_from(index: int) -> void:
	set_player_on_floe(index)
	mission._camera_rig._camera.make_current()
	mission._camera_rig.set_process(true)
	mission._camera_rig.global_position=mission._flaki.position+Vector3.UP*0.45
	mission._flaki._voice_player.stop()
	mission._flaki.set_physics_process(true)
	await press("flaki_voice")
	mission._flaki.set_physics_process(false)
	assert(root.get_camera_3d()==mission._camera_rig._camera)

func press(action: String) -> void:
	var event := InputEventAction.new()
	event.action=action
	event.pressed=true
	Input.parse_input_event(event)
	for frame in 3: await physics_frame
	event=InputEventAction.new()
	event.action=action
	event.pressed=false
	Input.parse_input_event(event)
	for frame in 2: await physics_frame

func capture(label: String) -> void:
	for frame in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://build/rescue_bait_qa/%s.png" % label)
