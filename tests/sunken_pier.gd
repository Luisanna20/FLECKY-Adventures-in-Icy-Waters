extends SceneTree

var mission
var progress = preload("res://scripts/campaign_progress.gd")
var save_path := "user://pier-test-%d.cfg" % Time.get_ticks_usec()

func _initialize() -> void:
	run.call_deferred()

func frames(n: int) -> void:
	for i in n: await physics_frame

func press(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await frames(3)
	event = InputEventAction.new()
	event.action = action
	Input.parse_input_event(event)
	await frames(3)

func run() -> void:
	set_meta("campaign_test_save",save_path)
	progress.save_flags(self,true,true,true)
	set_meta("flaki_auto_start",true)
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	await frames(12)
	var hub = current_scene.get_node("ExpeditionHub")
	if hub.pier_button.disabled: return finish("Third sector locked")
	hub.pier_button.pressed.emit()
	await scene_changed
	mission = current_scene
	await frames(10)
	var zone = mission.floe.get_node("ClimbZone_00")
	for i in 3:
		await press("climb_ice")
		await frames(60)
		if not mission._flaki.is_swimming(): return finish("Could not leave ice")
		mission._flaki.position = mission.pieces[i].position + Vector3.UP*1.05
		await frames(8)
		await press("catch_fish")
		if mission.held != -1: return finish("Undistracted crab lost its item")
		await press("flaki_voice")
		if not mission.guards[i].is_dancing(): return finish("Guard %d did not dance, distance %.2f, count %d" % [i,mission.guards[i].position.distance_to(mission._flaki.position),mission.guards[i].get_dance_count()])
		await press("catch_fish")
		if mission.held != i or mission.pieces[i].get_parent() != mission._flaki._head_root: return finish("Pickup failed")
		await frames(185)
		if mission.guards[i].is_dancing() or mission.held != i: return finish("Dance expiry or carry failed")
		mission._flaki.position = zone.get_water_position()
		await frames(5)
		await press("climb_ice")
		await frames(65)
		if mission.delivered != i+1: return finish("Delivery failed")
	await scene_changed
	await frames(75)
	if not current_scene._free_roam_active or not progress.load_flags(self).pier: return finish("Return to HQ failed")
	hub = current_scene.get_node("ExpeditionHub")
	if "✓" not in hub.pier_button.text: return finish("Missing chart completion")
	print("PIER_PASS three guarded items, three dances and deliveries, campaign saved, returned to bay")
	finish("")

func finish(error: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	if not error.is_empty(): push_error(error)
	quit(0 if error.is_empty() else 1)
