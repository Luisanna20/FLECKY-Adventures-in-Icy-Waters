extends SceneTree

var mission
var seal: CharacterBody3D
var progress = preload("res://scripts/campaign_progress.gd")
var save_file := "user://polynya-test-%d.cfg" % Time.get_ticks_usec()

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	set_meta("campaign_test_save", save_file)
	progress.save_flags(self, true, true)
	set_meta("flaki_auto_start", true)
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	for i in 10: await physics_frame
	var hub = current_scene.get_node("ExpeditionHub")
	if hub.polynya_button.disabled:
		fail("Rescue did not unlock the second sector")
		return
	hub.polynya_button.pressed.emit()
	await scene_changed
	mission = current_scene
	seal = mission._flaki
	seal.breach_started.connect(func(pos, speed): print("launch ",pos," speed ",speed))
	seal.splash_landed.connect(func(pos, speed): print("land ",pos," speed ",speed))
	# Exercise a failed approach at the surface, then back up and retry.
	await paddle(Vector2(0, 30), false, 175)
	if seal.position.z < 33:
		fail("Swam through outer ring")
		return
	await paddle(Vector2(0, 44))
	Input.action_press("dive_down")
	for i in 100: await physics_frame
	Input.action_release("dive_down")
	await paddle(Vector2(0, 30), false, 120)
	if seal.position.z < 33 or seal.position.y > -3:
		fail("Submerged rock barrier failed at %s" % seal.position)
		return
	await paddle(Vector2(0, 47))
	await jump_gate(Vector2(0, 33), Vector2(0, -1))
	await paddle(Vector2(14, 16))
	await paddle(Vector2(21, 8))
	await paddle(Vector2(28, 0))
	await jump_gate(Vector2(15, 0), Vector2(-1, 0))
	await paddle(Vector2(1.0, 0))
	Input.action_press("dive_down")
	for i in 80: await physics_frame
	Input.action_release("dive_down")
	if not mission.carrying:
		fail("Missing amber at %s" % seal.position)
		return
	await jump_gate(Vector2(15, 0), Vector2(1, 0))
	await paddle(Vector2(20, 9))
	await paddle(Vector2(13, 17))
	await paddle(Vector2(0, 18))
	await jump_gate(Vector2(0, 33), Vector2(0, 1))
	for i in 250: await physics_frame
	if not current_scene.has_node("ExpeditionHub") or not progress.load_flags(self).polynyas:
		fail("Return or persistence failed")
		return
	print("POLYNYAS_PASS: surface blocked, four input-driven jumps, amber recovered and bay restored")
	finish(0)

func steer(dir: Vector2) -> void:
	for action in ["move_forward","move_backward","move_left","move_right"]:
		Input.action_release(action)
	if absf(dir.x) > 0.005:
		Input.action_press("move_right" if dir.x>0 else "move_left", absf(dir.x))
	if absf(dir.y) > 0.005:
		Input.action_press("move_backward" if dir.y>0 else "move_forward", absf(dir.y))

func paddle(to: Vector2, require_arrival := true, frames := 500) -> void:
	Input.action_release("boost")
	for i in frames:
		var delta := to-Vector2(seal.position.x,seal.position.z)
		if delta.length()<0.45: break
		steer(delta.normalized())
		await physics_frame
	steer(Vector2.ZERO)
	for i in 40: await physics_frame
	if require_arrival and Vector2(seal.position.x,seal.position.z).distance_to(to)>2:
		fail("Missed waypoint %s at %s" % [to, seal.position])

func jump_gate(gate: Vector2, dir: Vector2) -> void:
	Input.action_press("swim_up")
	for i in 160: await physics_frame
	Input.action_release("swim_up")
	var before: int = seal.get_completed_breach_count()
	Input.action_press("boost")
	steer(dir)
	for i in 220:
		var remaining := (gate-Vector2(seal.position.x,seal.position.z)).dot(dir)
		if remaining < 6.0: Input.action_press("swim_up")
		await physics_frame
		if seal.get_completed_breach_count()>before: break
	Input.action_release("swim_up")
	Input.action_release("boost")
	steer(Vector2.ZERO)
	for i in 90: await physics_frame
	if (Vector2(seal.position.x,seal.position.z)-gate).dot(dir)<1.0 or seal.get_completed_breach_count()==before:
		fail("Failed jump at %s, landed %s" % [gate,seal.position])

func fail(message: String) -> void:
	push_error(message)
	finish(1)

func finish(code: int) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_file))
	quit(code)
