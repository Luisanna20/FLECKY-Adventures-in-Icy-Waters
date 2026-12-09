extends Node
## Runs against either the source project or the exported executable's PCK.
var game: Node3D
var qa_dir := ""
var captures := false

var tree: SceneTree
var root: Window

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	tree=get_tree()
	root=tree.root
	run.call_deferred()

func run() -> void:
	tree.create_timer(150).timeout.connect(func(): push_error("CAMPAIGN_TIMEOUT"); tree.quit(2))
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--qa-dir="): qa_dir=argument.trim_prefix("--qa-dir=")
	captures="--capture-release" in OS.get_cmdline_user_args()
	check(not qa_dir.is_empty(),"QA requires its own save directory")
	DirAccess.make_dir_recursive_absolute(qa_dir)
	tree.set_meta("campaign_test_save",qa_dir.path_join("campaign.cfg"))
	tree.set_meta("campaign_test_menu",true)
	var progress=load("res://scripts/campaign_progress.gd")
	check(progress.save_flags(tree,true,true)==OK)
	game=load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	tree.current_scene=game
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	root.size=Vector2i(1280,720)
	check(game._game_menus.is_main_menu_visible() and game._game_menus._has_campaign_progress)
	if captures: await capture("menu_continue")
	game._game_menus._on_start_pressed()
	await frames(45)
	var hub=game.get_node("ExpeditionHub")
	check(not hub.unlocked and not game._free_roam_active and game._caught_fish==0)
	check(not progress.load_flags(tree).tutorial and not progress.load_flags(tree).rescued)
	hub._depart()
	check(tree.current_scene==game,"Mission opened before completing the tutorial")
	if captures: await capture("tutorial")
	for index in 10:
		var fish=tree.get_first_node_in_group("catchable_fish")
		fish.set_physics_process(false)
		fish.global_position=Vector3(0,-2.4,-5)
		game._flaki.set_physics_process(false)
		game._flaki._movement_mode=FlakiController.MovementMode.SWIMMING
		game._flaki.position=Vector3(0,-2.4,-3)
		game._flaki.rotation=Vector3.ZERO
		game._flaki.velocity=Vector3.ZERO
		await press("catch_fish")
		check(game._caught_fish==index+1,"Tutorial catch count %d" % index)
		if index<9: check(not hub.unlocked)
		await frames(60)
	game._flaki.set_physics_process(true)
	for frame in 1500:
		if game._game_menus.is_victory_visible(): break
		await tree.physics_frame
	check(hub.unlocked and progress.load_flags(tree).tutorial and not progress.load_flags(tree).rescued)
	check(game._game_menus.is_victory_visible())
	check(game._game_menus.debug_free_roam_choice())
	var zone=hub.headquarters.get_node("ClimbZone_00")
	game._flaki._movement_mode=FlakiController.MovementMode.SWIMMING
	game._flaki.position=zone.get_water_position()
	game._flaki.velocity=Vector3.ZERO
	await frames(3)
	await press("climb_ice")
	await frames(65)
	check(hub.panel.visible,"Headquarters map did not open on landing")
	check("✓" not in hub.mission_button.text,"New campaign kept an old completed marker")
	if captures: await capture("map")
	print("CAMPAIGN_TUTORIAL_PASS menu new_game ten_real_catches unlock headquarters_map")
	hub._depart()
	await tree.scene_changed
	game=tree.current_scene
	await frames(10)
	check(game.get_script().resource_path=="res://scripts/rescue_mission.gd")
	for step in 3:
		game._flaki.set_physics_process(false)
		game._flaki._movement_mode=FlakiController.MovementMode.SWIMMING
		game._flaki.rotation=Vector3.ZERO
		game._flaki.position=Vector3(-34,-2.4,-3)
		game._flaki.velocity=Vector3.ZERO
		var fish=tree.get_first_node_in_group("catchable_fish")
		fish.set_physics_process(false)
		fish.global_position=Vector3(-34,-2.4,-5)
		await press("catch_fish")
		check(is_instance_valid(game.bait.held_fish))
		var a: Vector3=game.RESCUE_ROUTE[step]
		var b: Vector3=game.RESCUE_ROUTE[step+1]
		game._flaki.begin_on_ice(game._pup_landing(step+1)+Vector3.UP*0.3,game.route_floes[step+1])
		var direction := (b-a).normalized()
		var target := a.lerp(b,0.5)+Vector3(direction.z,0,-direction.x)*18
		var offset: Vector3=target-game._flaki.position
		var yaw := atan2(-offset.x,-offset.z)
		game._flaki.rotation.y=yaw
		game._camera_rig.set_preview_angles(rad_to_deg(yaw),-20)
		await frames(3)
		await press("throw_bait")
		check(game.bait.airborne)
		for frame in 600:
			if game.shark_state=="feeding" and game.feeding_serial==game.bait.bait_serial: break
			await tree.physics_frame
		check(game._route_is_clear() and game.feeding_remaining>9)
		game._flaki._voice_player.stop()
		game._flaki.set_physics_process(true)
		await press("flaki_voice")
		check(game.crossing)
		for frame in 500:
			if not game.crossing: break
			await tree.physics_frame
		check(game.rescue_step==step+1)
	check(game.finished and progress.load_flags(tree).rescued)
	# Completion must return automatically, without calling the B handler.
	await tree.scene_changed
	game=tree.current_scene
	await frames(75)
	hub=game.get_node("ExpeditionHub")
	check(game._free_roam_active and game._flaki.is_swimming())
	check(game._flaki.is_physics_processing() and not hub.panel.visible)
	check(hub.unlocked and hub.rescued and game._shark_manager.is_disabled_for_victory())
	check(game._fish_manager.is_free_roam_mode() and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED)
	var start: Vector3=game._flaki.position
	Input.action_press("move_right")
	await frames(45)
	Input.action_release("move_right")
	check(game._flaki.position.distance_to(start)>0.5,"Returned player cannot swim")
	if captures: await capture("returned")
	print("CAMPAIGN_RESCUE_PASS three_baits three_crossings automatic_return active_free_swimming")
	game._game_menus._on_return_to_menu_pressed()
	await tree.scene_changed
	game=tree.current_scene
	check(game._game_menus.is_main_menu_visible() and game._game_menus._has_campaign_progress)
	game._game_menus._on_campaign_continue_pressed()
	await frames(50)
	check(game._free_roam_active and game.get_node("ExpeditionHub").rescued)
	if game.get_node("ExpeditionHub").panel.visible: game.get_node("ExpeditionHub")._close()
	game._game_menus._on_return_to_menu_pressed()
	await tree.scene_changed
	game=tree.current_scene
	game._game_menus._on_start_pressed()
	await frames(45)
	check(not game._free_roam_active and game._caught_fish==0 and not game.get_node("ExpeditionHub").unlocked)
	check(not progress.load_flags(tree).tutorial and not progress.load_flags(tree).rescued)
	print("CAMPAIGN_RELEASE_PASS version=",ProjectSettings.get_setting("application/config/version")," persisted_continue new_game_reset")
	game.queue_free()
	await frames(3)
	tree.quit()

func frames(count: int) -> void:
	for frame in count: await tree.physics_frame

func press(action: String) -> void:
	var event := InputEventAction.new()
	event.action=action
	event.pressed=true
	Input.parse_input_event(event)
	for frame in 3: await tree.process_frame
	event=InputEventAction.new()
	event.action=action
	Input.parse_input_event(event)
	for frame in 2: await tree.process_frame

func capture(label: String) -> void:
	for frame in 3: await tree.process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(qa_dir.path_join(label+".png"))

func check(condition: bool, message: String="") -> void:
	if not condition:
		push_error("CAMPAIGN_FAIL "+message)
		tree.quit(2)
