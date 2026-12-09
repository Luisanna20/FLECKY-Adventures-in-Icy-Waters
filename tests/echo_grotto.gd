extends SceneTree

var game
var progress = preload("res://scripts/campaign_progress.gd")
var save_file := "user://echo-test-%d.cfg" % Time.get_ticks_usec()

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	set_meta("campaign_test_save",save_file)
	progress.save_flags(self,true,true,true,true)
	set_meta("flaki_auto_start",true)
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	for i in 12: await physics_frame
	var hub = current_scene.get_node("ExpeditionHub")
	if hub.echo_button.disabled: return finish("Fourth sector locked")
	hub.echo_button.pressed.emit()
	await scene_changed
	game = current_scene
	for i in 30: await physics_frame
	if game.caves.size()!=3 or game.light.light_energy!=0: return finish("Invalid initial grottoes")
	var walls: MeshInstance3D = game.get_node("ExpandedIcyBay/ChannelWalls")
	if not closed_shell(walls.mesh): return finish("Open or misoriented wall mesh")
	var bounds := walls.mesh.get_aabb()
	if bounds.position.y>-18 or bounds.end.y<6: return finish("Wall vertical extent too small")
	var event := InputEventAction.new()
	event.action = "flaki_voice"
	event.pressed = true
	Input.parse_input_event(event)
	for i in 3: await physics_frame
	event = InputEventAction.new()
	event.action = "flaki_voice"
	Input.parse_input_event(event)
	if game.delay<=0 or game.answered: return finish("Missing travel delay")
	var heard := false
	var lit := false
	for i in 255:
		await physics_frame
		heard = heard or game.reply.playing
		lit = lit or game.glow.modulate.a>0.6
	if not heard or not lit or game.light.light_energy>0.01: return finish("Missing or stuck echo cue")
	# The call must travel through the western gap even when the hermit
	# is in the far east. The northern wall blocks the straight shortcut.
	if game.reply.global_position.x > -7 or game.glow.global_position.distance_to(game.reply.global_position)>0.1:
		return finish("First reply did not come through the open channel")
	Input.action_press("move_forward")
	for i in 140: await physics_frame
	clear_input()
	if game._flaki.position.z<21: return finish("Crossed the first ridge")
	if not await swim_to(Vector3(0,-7,28)): return finish("Could not back away")
	for point in [Vector3(14,-7,28),Vector3(28,-7,28),Vector3(28,-7,14)]:
		if not await swim_to(point): return finish("Blind arm inaccessible")
	game._on_call(game._flaki.position)
	if game.reply.global_position.z<21: return finish("Echo led through the dead end wall")
	var path: PackedVector2Array = game.channels.route(game._flaki.position,game.home.position)
	if path.size()<10: return finish("Route skipped junctions")
	for i in range(1,path.size()-1):
		if not await swim_to(Vector3(path[i].x,-7,path[i].y)): return finish("Channel obstructed")
	print("Echo source cave ",game.caves.find(game.home))
	var outside: Vector3 = game.home.to_global(Vector3(0,-10,-4))
	if not await swim_to(outside): return finish("Entrance inaccessible")
	if game.found: return finish("Triggered outside cave")
	if not await swim_to(game.hermit.global_position): return finish("Hermit inaccessible")
	for i in 270: await physics_frame
	if not current_scene.has_node("ExpeditionHub") or not progress.load_flags(self).echo or not current_scene._free_roam_active:
		return finish("Return or persistence failed")
	print("ECHO_PASS delayed spatial sound and light, swam into grotto, saved, returned home")
	finish("")

func swim_to(point: Vector3) -> bool:
	for i in 1100:
		var d: Vector3 = point-game._flaki.position
		if d.length()<1.2 or game.found:
			clear_input()
			return true
		clear_input()
		var h := Vector2(d.x,d.z).normalized()
		if Vector2(d.x,d.z).length()>0.65:
			Input.action_press("move_right" if h.x>0 else "move_left",absf(h.x))
			Input.action_press("move_backward" if h.y>0 else "move_forward",absf(h.y))
		if absf(d.y)>0.35: Input.action_press("swim_up" if d.y>0 else "dive_down")
		await physics_frame
	print("Stuck at ",game._flaki.position," toward ",point)
	clear_input()
	return false

func clear_input() -> void:
	for action in ["move_left","move_right","move_backward","move_forward","swim_up","dive_down"]:
		Input.action_release(action)

func finish(message: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_file))
	if not message.is_empty(): push_error(message)
	quit(0 if message.is_empty() else 1)

# Every undirected mesh edge must have exactly two opposite incidences.
func closed_shell(mesh: Mesh) -> bool:
	var vertex_ids := {}
	var incidence := {}
	var faces := mesh.get_faces()
	for i in range(0,faces.size(),3):
		for j in 3:
			var p := faces[i+j]
			var q := faces[i+(j+1)%3]
			if not vertex_ids.has(p): vertex_ids[p]=vertex_ids.size()
			if not vertex_ids.has(q): vertex_ids[q]=vertex_ids.size()
			var a: int = vertex_ids[p]
			var b: int = vertex_ids[q]
			if a==b: return false
			var key := Vector2i(mini(a,b),maxi(a,b))
			var counts: Vector2i = incidence.get(key,Vector2i.ZERO)
			incidence[key] = counts + (Vector2i.RIGHT if a<b else Vector2i.DOWN)
	for count in incidence.values():
		if count!=Vector2i.ONE: return false
	return not incidence.is_empty()
