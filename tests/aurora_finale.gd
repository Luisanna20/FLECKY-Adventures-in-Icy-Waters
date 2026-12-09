extends SceneTree

var mission: Node3D
var progress = preload("res://scripts/campaign_progress.gd")
var save_file := "user://aurora-test-%d.cfg" % Time.get_ticks_usec()

func _initialize() -> void:
	run.call_deferred()

func press(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	for i in 3: await physics_frame
	event = InputEventAction.new()
	event.action = action
	Input.parse_input_event(event)
	for i in 2: await physics_frame

func run() -> void:
	set_meta("campaign_test_save", save_file)
	progress.save_flags(self, true, true, true, true, true, true)
	set_meta("flaki_auto_start", true)
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	for i in 12: await physics_frame
	var hub = current_scene.get_node("ExpeditionHub")
	if hub.aurora_button.disabled:
		return finish("Sixth sector locked")
	hub.aurora_button.pressed.emit()
	await scene_changed
	mission = current_scene
	for i in 12: await physics_frame
	if mission.beacons.size() != 3 or mission.sharks.size() != 2:
		return finish("Unexpected aurora finale setup")
	if not is_instance_valid(mission.aurora_sky_material):
		return finish("Aurora sky shader was not applied")

	# Pause hides both mission HUD and shark patrol markers.
	mission._game_menus.set_paused(true)
	if mission.mission_layer.visible or mission.sharks[0].marker.layer.visible or mission.sharks[1].marker.layer.visible:
		return finish("Pause did not hide aurora HUD or shark markers")
	mission._game_menus.set_paused(false)

	# Stealth: ice safety blocks pursuit; close swimming triggers warning/pursuit.
	var flaki: FlakiController = mission._flaki
	flaki._movement_mode = FlakiController.MovementMode.SWIMMING
	flaki.global_position = Vector3(-12.0, -3.0, -12.0)
	mission.sharks[0].node.global_position = flaki.global_position + Vector3(0.0, 0.0, 6.0)
	for i in 12: await process_frame
	if mission.sharks[0].state not in ["warning", "pursuit"]:
		return finish("Patrol shark ignored close swimming player: %s" % mission.sharks[0].state)
	# Retreat to safe ice clears pursuit.
	var zone: IceExitZone = mission.safe_floes[0].get_node("ClimbZone_00")
	flaki.begin_on_ice(zone.get_landing_position(), zone)
	for i in 10: await process_frame
	if mission.sharks[0].state != "retreat":
		return finish("Safe ice did not break shark pursuit")

	# Ignite all 3 beacons using Flecky's voice (V).
	for index in mission.beacons.size():
		flaki._movement_mode = FlakiController.MovementMode.SWIMMING
		flaki._voice_player.stop()
		flaki.global_position = mission.beacons[index].target + Vector3(0.0, 0.8, 3.0)
		await press("flaki_voice")
		if not mission.beacons[index].lit or mission.lit_count != index + 1:
			return finish("Beacon %d did not ignite on voice" % index)

	if not mission.finished:
		return finish("Finale did not finish after 3rd beacon")
	await scene_changed
	for i in 25: await physics_frame
	if not current_scene.has_node("ExpeditionHub") or not progress.load_flags(self).aurora:
		return finish("Return or aurora persistence failed")
	hub = current_scene.get_node("ExpeditionHub")
	if not hub.aurora_mode:
		return finish("Home bay did not activate Aurora celebration mode on return")
	if hub.headquarters.get_node_or_null("HeadquartersAuroraOctopus") == null:
		return finish("Missing celebration octopus guest in HQ")
	# Test toggling Day / Aurora sky in home bay.
	hub._toggle_aurora_sky()
	if hub.aurora_mode:
		return finish("Sky toggle failed to switch back to Day")
	hub._toggle_aurora_sky()
	if not hub.aurora_mode:
		return finish("Sky toggle failed to switch back to Aurora")
	print("AURORA_FINALE_PASS night_sky two_sharks stealth_and_ice three_beacons_voice celebration_hq sky_toggle")
	finish("")

func finish(error: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_file))
	if not error.is_empty():
		push_error(error)
	quit(0 if error.is_empty() else 1)
