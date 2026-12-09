extends SceneTree

var mission: Node3D
var progress = preload("res://scripts/campaign_progress.gd")
var save_file := "user://strait-test-%d.cfg" % Time.get_ticks_usec()

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	set_meta("campaign_test_save", save_file)
	progress.save_flags(self, true, true, true, true, true)
	set_meta("flaki_auto_start", true)
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	for i in 12: await physics_frame
	var hub = current_scene.get_node("ExpeditionHub")
	if hub.strait_button.disabled:
		return finish("Fifth sector locked")
	hub.strait_button.pressed.emit()
	await scene_changed
	mission = current_scene
	for i in 12: await physics_frame
	var flaki: FlakiController = mission._flaki
	# 1. Open channel during surge must push Flecky south (+Z).
	mission.cycle_time = 6.2
	flaki.global_position = Vector3(0.0, -5.5, 10.0)
	flaki.velocity = Vector3.ZERO
	var z_open_start := flaki.global_position.z
	for i in 45: await physics_frame
	if mission.sheltered or flaki.global_position.z <= z_open_start + 1.5:
		return finish("Surge did not push unsheltered Flecky south: %.2f -> %.2f" % [z_open_start, flaki.global_position.z])

	# 2. South side of a shelter rock must block the current.
	mission.cycle_time = 6.2
	var rock_pos: Vector2 = mission.SHELTER_ROCKS[1]
	flaki.global_position = Vector3(rock_pos.x, -6.5, rock_pos.y + 4.4)
	flaki.velocity = Vector3.ZERO
	var z_cover_start := flaki.global_position.z
	for i in 45: await physics_frame
	if not mission.sheltered or absf(flaki.global_position.z - z_cover_start) > 0.45:
		return finish("Rock shelter did not protect Flecky: sheltered=%s drift=%.2f" % [mission.sheltered, flaki.global_position.z - z_cover_start])

	# 3. Collect all three wind shells.
	mission.cycle_time = 0.5
	for i in mission.SHELL_POSITIONS.size():
		flaki.global_position = mission.SHELL_POSITIONS[i]
		for f in 5: await process_frame
		if mission.collected != i + 1:
			return finish("Shell %d was not collected" % i)

	# 4. Reach the quiet cove goal and return home with persisted strait flag.
	flaki.global_position = mission.GOAL_POSITION
	for f in 6: await process_frame
	if not mission.finished:
		return finish("Mission did not finish at Quiet Cove")
	await scene_changed
	for f in 20: await physics_frame
	if not current_scene.has_node("ExpeditionHub") or not progress.load_flags(self).strait:
		return finish("Return or strait persistence failed")
	hub = current_scene.get_node("ExpeditionHub")
	if hub.headquarters.get_node_or_null("HeadquartersShell") == null:
		return finish("Missing HeadquartersShell reward in HQ")
	print("STRAIT_PASS surge_push rock_shelter three_shells quiet_cove hq_shell_reward")
	finish("")

func finish(error: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_file))
	if not error.is_empty():
		push_error(error)
	quit(0 if error.is_empty() else 1)
