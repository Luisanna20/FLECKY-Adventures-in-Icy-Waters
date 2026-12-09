extends Node
const PROGRESS = preload("res://scripts/campaign_progress.gd")
const AURORA_SKY_SHADER = preload("res://shaders/aurora_sky.gdshader")
var game: Node3D
var unlocked := false
var rescued := false
var headquarters: Node3D
var panel: PanelContainer
var opened := false
var was_near := false
var persistence := true
var departing := false
var mission_button: Button
var polynya_button: Button
var echo_button: Button
var echo_done := false
var pier_button: Button
var pier := false
var polynyas := false
var strait_button: Button
var strait := false
var aurora_button: Button
var aurora := false
var aurora_mode := false
var sky_toggle_button: Button
var _day_sky: Sky
var _aurora_sky: Sky
var rescued_baby: FlakiController

func _ready() -> void:
	game=get_parent()
	persistence=PROGRESS.persistent(get_tree())
	var flags := PROGRESS.load_flags(get_tree())
	unlocked=flags.tutorial
	rescued=flags.rescued
	polynyas=flags.polynyas
	echo_done=flags.get("echo",false)
	pier=flags.get("pier",false)
	strait=flags.get("strait",false)
	aurora=flags.get("aurora",false)
	if is_instance_valid(game._environment):
		_day_sky=game._environment.sky
	if get_tree().get_meta("rescue_completed",false):
		rescued=true
		get_tree().remove_meta("rescue_completed")
	var celebrate := bool(get_tree().get_meta("celebrate_aurora",false))
	if celebrate:
		aurora=true
		get_tree().remove_meta("celebrate_aurora")
	game._demo_flow.victory_ready.connect(_unlock)
	game._game_menus.game_started.connect(_resume)
	game._game_menus.new_game_requested.connect(_new_game)
	game._game_menus.free_roam_requested.connect(_resume)
	_build_map()
	if celebrate:
		_apply_home_sky(true)
	if get_tree().get_meta("return_to_hub",false):
		get_tree().remove_meta("return_to_hub")
		unlocked=true
		_resume.call_deferred(true)

func _unlock() -> void:
	unlocked=true
	_save()
	_build_headquarters()

func _save() -> void:
	PROGRESS.save_flags(get_tree(),unlocked,rescued)

func _new_game() -> void:
	unlocked=false
	rescued=false
	polynyas=false
	pier=false
	echo_done=false
	strait=false
	aurora=false
	_apply_home_sky(false)
	if is_instance_valid(sky_toggle_button):
		sky_toggle_button.visible=false
	aurora_button.disabled=true
	aurora_button.text="06\nНочь\nсияния"
	aurora_button.tooltip_text="Откроется после Пролива течений"
	strait_button.disabled=true
	strait_button.text="05\nПролив\nтечений"
	strait_button.tooltip_text="Откроется после ледяных гротов"
	echo_button.disabled=true
	echo_button.text="04\nЭхо в ледяных\nгротах"
	echo_button.tooltip_text="Откроется после затонувшего причала"
	pier_button.disabled=true
	pier_button.tooltip_text="Откроется после Запертых полыней"
	pier_button.text="03\nТанцуй,\nклешня!"
	polynya_button.disabled=true
	polynya_button.tooltip_text="Откроется после спасения тюленёнка"
	polynya_button.text="02\nЗапертые\nполыньи"
	_save()
	if is_instance_valid(mission_button):
		mission_button.text="01\nЛедяная\nпереправа"

func _resume(returning: bool=false) -> void:
	if not unlocked: return
	game._shark_manager.end_demo()
	game._on_free_roam_requested()
	_build_headquarters()
	if returning:
		# Arrive swimming with controls active; the map opens only on a later visit.
		was_near=true
		var zone: IceExitZone=headquarters.get_node("ClimbZone_00")
		game._flaki.enter_water(zone.get_water_position())
	elif is_instance_valid(headquarters) and game._flaki.is_on_ice() and game._flaki.global_position.distance_to(headquarters.global_position)<9.0:
		# Do not pop the chart immediately on Continue while standing at headquarters.
		was_near=true

func _build_headquarters() -> void:
	if is_instance_valid(headquarters): return
	headquarters=game.get_node("ExpandedIcyBay/IceFloe_00")
	var table := MeshInstance3D.new()
	table.name="ExpeditionMapTable"
	var box := BoxMesh.new()
	box.size=Vector3(2.8,0.18,1.8)
	table.mesh=box
	table.position=Vector3(0,1.2,0)
	var material := StandardMaterial3D.new()
	material.albedo_color=Color(0.25,0.51,0.55)
	table.material_override=material
	headquarters.add_child(table)
	if polynyas:
		var amber := MeshInstance3D.new()
		amber.name="HeadquartersAmber"
		var stone := SphereMesh.new()
		stone.radial_segments=7
		stone.rings=3
		amber.mesh=stone
		amber.scale=Vector3(0.42,0.28,0.34)
		var resin := StandardMaterial3D.new()
		resin.albedo_color=Color(1.0,0.52,0.08)
		resin.emission_enabled=true
		resin.emission=Color(1.0,0.38,0.05)
		amber.material_override=resin
		amber.position=Vector3(0.0,1.42,-0.56)
		headquarters.add_child(amber)
	if pier:
		for i in 3:
			var keepsake := preload("res://scripts/pier_salvage.gd").make(i)
			keepsake.scale=Vector3.ONE*0.60
			keepsake.position=Vector3((i-1)*0.85,1.30,0.18)
			headquarters.add_child(keepsake)
	if echo_done:
		var crystal_root := Node3D.new()
		crystal_root.name="HeadquartersEchoCrystal"
		crystal_root.position=Vector3(-0.92,1.29,-0.52)
		headquarters.add_child(crystal_root)
		var crystal_mat := StandardMaterial3D.new()
		crystal_mat.albedo_color=Color(0.24,0.70,0.92)
		crystal_mat.roughness=0.24
		crystal_mat.emission_enabled=true
		crystal_mat.emission=Color(0.14,0.56,0.88)
		crystal_mat.emission_energy_multiplier=1.15
		for shard_data in [[Vector3(0,0.28,0),0.56,0.14,0.0],[Vector3(-0.14,0.18,0.06),0.36,0.09,0.28],[Vector3(0.13,0.16,-0.05),0.32,0.08,-0.25]]:
			var shard := MeshInstance3D.new()
			var mesh := CylinderMesh.new()
			mesh.top_radius=0.0
			mesh.bottom_radius=float(shard_data[2])
			mesh.height=float(shard_data[1])
			mesh.radial_segments=6
			shard.mesh=mesh
			shard.material_override=crystal_mat
			shard.position=shard_data[0]
			shard.rotation.z=float(shard_data[3])
			crystal_root.add_child(shard)
		var echo_glow := OmniLight3D.new()
		echo_glow.position=Vector3(0,0.45,0)
		echo_glow.light_color=Color(0.28,0.78,1.0)
		echo_glow.light_energy=0.85
		echo_glow.omni_range=3.2
		echo_glow.shadow_enabled=false
		crystal_root.add_child(echo_glow)
	if strait:
		var shell: Node3D = load("res://scripts/current_strait.gd").make_shell_mesh()
		shell.name="HeadquartersShell"
		shell.scale=Vector3.ONE*0.62
		shell.position=Vector3(0.92,1.31,-0.52)
		headquarters.add_child(shell)
	if aurora:
		var guest_octopus := AmbientOctopus.new()
		guest_octopus.name="HeadquartersAuroraOctopus"
		headquarters.add_child(guest_octopus)
		guest_octopus.configure(headquarters.to_global(Vector3(-4.2,-2.2,5.6)),0.6,true,game._flaki)
		guest_octopus.scale=Vector3.ONE*0.75
		var aurora_lantern := OmniLight3D.new()
		aurora_lantern.name="HeadquartersAuroraGlow"
		aurora_lantern.position=Vector3(0.0,2.1,0.0)
		aurora_lantern.light_color=Color(0.24,0.96,0.72)
		aurora_lantern.light_energy=1.35
		aurora_lantern.omni_range=9.5
		headquarters.add_child(aurora_lantern)
	var wood := StandardMaterial3D.new()
	wood.albedo_color=Color(0.30,0.21,0.13)
	wood.roughness=0.9
	for x in [-1.0,1.0]:
		for z in [-0.6,0.6]:
			var leg := MeshInstance3D.new()
			var post := CylinderMesh.new()
			post.top_radius=0.08; post.bottom_radius=0.09; post.height=0.65
			leg.mesh=post; leg.material_override=wood
			leg.position=Vector3(x,0.82,z)
			headquarters.add_child(leg)
	var label := Label3D.new()
	label.text="ШТАБ • КАРТА ЭКСПЕДИЦИЙ"
	label.position=Vector3(0,2.4,0)
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size=48
	headquarters.add_child(label)
	if rescued:
		rescued_baby=load("res://scenes/flaki.tscn").instantiate()
		game.add_child(rescued_baby)
		rescued_baby.scale=Vector3.ONE*0.45
		rescued_baby.remove_from_group("player")
		var baby_y := 1.1
		if headquarters.has_meta("ice_profile"):
			baby_y=headquarters.get_meta("ice_profile").top_height(2.0,0.0)+0.23
		rescued_baby.begin_on_ice(headquarters.to_global(Vector3(2.0,baby_y,0.0)),null)
		rescued_baby.set_physics_process(false)

func _build_map() -> void:
	var layer := CanvasLayer.new()
	layer.layer=30
	add_child(layer)
	panel=PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal=Control.GROW_DIRECTION_BOTH
	panel.grow_vertical=Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size=Vector2(700,480)
	var style := StyleBoxFlat.new()
	style.bg_color=Color(0.025,0.12,0.19,0.97)
	style.content_margin_left=18; style.content_margin_right=18
	style.content_margin_top=18; style.content_margin_bottom=18
	panel.add_theme_stylebox_override("panel",style)
	layer.add_child(panel)
	var rows := VBoxContainer.new()
	panel.add_child(rows)
	var title := Label.new()
	title.text="КАРТА МОРЯ • ЭКСПЕДИЦИИ"
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size",28)
	rows.add_child(title)
	var description := Label.new()
	description.text="01 • Ледяная переправа   •   02 • Запертые полыньи   •   03 • Танцуй, клешня!\n04 • Эхо в гротах   •   05 • Пролив течений (Shift)   •   06 • Финал: Ночь сияния"
	description.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(description)
	var grid := preload("res://scripts/sea_chart.gd").new()
	grid.columns=3
	grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	rows.add_child(grid)
	for index in 6:
		var button := Button.new()
		button.custom_minimum_size=Vector2(216,130)
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		button.text=("01\nЛедяная\nпереправа\n✓ Пройдено" if rescued else "01\nЛедяная\nпереправа") if index==0 else ""
		button.tooltip_text="Спасти тюленёнка" if index==0 else ""
		button.disabled=index>0
		for state in ["normal","disabled","hover","pressed","focus"]:
			var cell := StyleBoxFlat.new()
			cell.bg_color=Color(0.02,0.10,0.17,0.16 if state=="normal" else (0.03 if state=="hover" else 0.40))
			button.add_theme_stylebox_override(state,cell)
		grid.add_child(button)
		if index==0:
			mission_button=button
			button.pressed.connect(_depart)
		elif index==1:
			polynya_button=button
			button.text="02\nЗапертые\nполыньи"+("\n✓ Пройдено" if polynyas else "")
			button.disabled=not rescued
			button.tooltip_text="Верните янтарь из ледяных колец" if rescued else "Откроется после спасения тюленёнка"
			button.pressed.connect(_depart.bind(2))
		elif index==2:
			pier_button=button
			button.text="03\nТанцуй,\nклешня!"+("\n✓ Пройдено" if pier else "")
			button.disabled=not polynyas
			button.tooltip_text="Верните вещи из затонувшего причала" if polynyas else "Откроется после Запертых полыней"
			button.pressed.connect(_depart.bind(3))
		elif index==3:
			echo_button=button
			button.text="04\nЭхо в ледяных\nгротах"+("\n✓ Пройдено" if echo_done else "")
			button.disabled=not pier
			button.tooltip_text="Найдите осьминога по эху" if pier else "Откроется после затонувшего причала"
			button.pressed.connect(_depart.bind(4))
		elif index==4:
			strait_button=button
			button.text="05\nПролив\nтечений"+("\n✓ Пройдено" if strait else "")
			button.disabled=not echo_done
			button.tooltip_text="Прорвитесь сквозь потоки на Shift и соберите 3 ракушки" if echo_done else "Откроется после ледяных гротов"
			button.pressed.connect(_depart.bind(5))
		elif index==5:
			aurora_button=button
			button.text="06\nНочь\nсияния"+("\n✓ Пройдено" if aurora else "")
			button.disabled=not strait
			button.tooltip_text="Зажгите 3 маяка под северным сиянием" if strait else "Откроется после Пролива течений"
			button.pressed.connect(_depart.bind(6))
	sky_toggle_button=Button.new()
	sky_toggle_button.text="Небо бухты: День → Включить северное сияние"
	sky_toggle_button.visible=aurora
	sky_toggle_button.pressed.connect(_toggle_aurora_sky)
	rows.add_child(sky_toggle_button)
	var close := Button.new()
	close.text="Вернуться к плаванию"
	close.pressed.connect(_close)
	rows.add_child(close)
	panel.hide()

func _process(delta: float) -> void:
	if is_instance_valid(rescued_baby):
		rescued_baby._animate_ice_pose(delta)
		rescued_baby._animate_face(delta)
	if not unlocked or not game._free_roam_active or not is_instance_valid(headquarters): return
	if "--smoke-test" in OS.get_cmdline_user_args(): return
	var near: bool = game._flaki.is_on_ice() and game._flaki.global_position.distance_to(headquarters.global_position)<9.0
	if near and not was_near: _open()
	was_near=near

func _open() -> void:
	if not unlocked or not is_instance_valid(headquarters): return
	opened=true
	panel.show()
	game._hud_canvas.hide()
	game._flaki.set_physics_process(false)
	game._camera_rig.set_process(false)
	game._camera_rig.set_process_unhandled_input(false)
	game._game_menus.set_process_unhandled_input(false)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE

func _close() -> void:
	opened=false
	panel.hide()
	game._hud_canvas.show()
	game._flaki.set_physics_process(true)
	game._camera_rig.set_process(true)
	game._camera_rig.set_process_unhandled_input(true)
	game._game_menus.set_process_unhandled_input(true)
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func _depart(sector: int=1) -> void:
	if (
		not unlocked
		or departing
		or (sector==2 and not rescued)
		or (sector==3 and not polynyas)
		or (sector==4 and not pier)
		or (sector==5 and not echo_done)
		or (sector==6 and not strait)
	): return
	departing=true
	get_tree().set_meta("flaki_auto_start",true)
	var scenes := [
		"res://scenes/rescue_mission.tscn",
		"res://scenes/locked_polynyas.tscn",
		"res://scenes/sunken_pier.tscn",
		"res://scenes/echo_grotto.tscn",
		"res://scenes/current_strait.tscn",
		"res://scenes/aurora_finale.tscn",
	]
	get_tree().change_scene_to_file(scenes[sector-1])

func _toggle_aurora_sky() -> void:
	_apply_home_sky(not aurora_mode)

func _apply_home_sky(enabled: bool) -> void:
	aurora_mode=enabled
	if is_instance_valid(sky_toggle_button):
		sky_toggle_button.visible=aurora
		sky_toggle_button.text=(
			"Небо бухты: Северное сияние → Переключить на день"
			if aurora_mode
			else "Небо бухты: День → Включить северное сияние"
		)
	if not is_instance_valid(game) or not is_instance_valid(game._environment):
		return
	var water_ctrl := game.get_node_or_null("WaterEnvironmentController") as WaterEnvironmentController
	var sun := game.get_node_or_null("ColdSun") as DirectionalLight3D
	if aurora_mode:
		if _aurora_sky == null:
			var sky_mat := ShaderMaterial.new()
			sky_mat.shader=AURORA_SKY_SHADER
			sky_mat.set_shader_parameter("zenith_color",Color(0.012,0.042,0.095))
			sky_mat.set_shader_parameter("horizon_color",Color(0.06,0.19,0.28))
			sky_mat.set_shader_parameter("lower_sky_color",Color(0.015,0.06,0.11))
			sky_mat.set_shader_parameter("aurora_brightness",1.65)
			sky_mat.set_shader_parameter("sun_brightness",0.25)
			sky_mat.set_shader_parameter("sun_color",Color(0.78,0.92,1.0))
			_aurora_sky=Sky.new()
			_aurora_sky.sky_material=sky_mat
		game._environment.sky=_aurora_sky
		if is_instance_valid(sun):
			sun.light_color=Color(0.58,0.80,0.98)
			sun.light_energy=0.92
		if is_instance_valid(water_ctrl):
			water_ctrl.night_mode=true
	else:
		if _day_sky != null:
			game._environment.sky=_day_sky
		if is_instance_valid(sun):
			sun.light_color=Color(0.80,0.92,1.0)
			sun.light_energy=1.45
		if is_instance_valid(water_ctrl):
			water_ctrl.night_mode=false

func _input(event: InputEvent) -> void:
	if opened and event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		_close()
		get_viewport().set_input_as_handled()
