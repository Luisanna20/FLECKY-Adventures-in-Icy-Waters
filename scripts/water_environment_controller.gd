class_name WaterEnvironmentController
extends Node

const OVERLAY_SHADER := preload("res://shaders/underwater_overlay.gdshader")
const SUN_SHAFTS := preload("res://scripts/underwater_sunlight.gd")

var water_level := 0.0
var underwater_fog_multiplier := 1.0
var night_mode := false
var underwater_amount := 0.0
var _depth_amount := 0.0
var _environment: Environment
var _overlay_material: ShaderMaterial
var _low_pass: AudioEffectLowPassFilter


func configure(environment: Environment, surface_height: float) -> void:
	_environment = environment
	water_level = surface_height
	_build_overlay()
	_setup_audio_filter()
	var sunlight := SUN_SHAFTS.new()
	sunlight.name = "UnderwaterSunlight"
	add_child(sunlight)


func _process(delta: float) -> void:
	if not is_instance_valid(_environment):
		return
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(camera):
		return

	var target := 1.0 if camera.global_position.y < water_level - 0.10 else 0.0
	underwater_amount = move_toward(underwater_amount, target, delta * 1.85)
	var camera_depth := maxf(water_level - camera.global_position.y, 0.0)
	_depth_amount = lerpf(_depth_amount, clampf(camera_depth / 12.0, 0.0, 1.0), minf(delta * 2.5, 1.0))
	_overlay_material.set_shader_parameter("underwater_amount", underwater_amount)
	_overlay_material.set_shader_parameter("depth_amount", _depth_amount)

	var surface_bg := Color(0.018, 0.06, 0.12) if night_mode else Color(0.12, 0.31, 0.43)
	var deep_bg := Color(0.012, 0.14, 0.20) if night_mode else Color(0.025, 0.31, 0.39)
	var surface_ambient := Color(0.24, 0.48, 0.60) if night_mode else Color(0.48, 0.67, 0.76)
	var deep_ambient := Color(0.22, 0.44, 0.52) if night_mode else Color(0.48, 0.62, 0.65)
	var surface_fog := Color(0.06, 0.21, 0.30) if night_mode else Color(0.34, 0.55, 0.64)
	var deep_fog := Color(0.028, 0.14, 0.20) if night_mode else Color(0.055, 0.25, 0.31)
	var base_ambient_energy := 0.62 if night_mode else 0.72
	_environment.background_color = surface_bg.lerp(deep_bg, underwater_amount)
	_environment.ambient_light_color = surface_ambient.lerp(deep_ambient, underwater_amount)
	_environment.ambient_light_energy = lerpf(base_ambient_energy, lerpf(base_ambient_energy, 0.48 if night_mode else 0.57, _depth_amount), underwater_amount)
	_environment.fog_light_color = surface_fog.lerp(deep_fog, underwater_amount)
	_environment.fog_density = lerpf(0.004, lerpf(0.012, 0.021, _depth_amount) * underwater_fog_multiplier, underwater_amount)
	_environment.fog_height_density = lerpf(0.018, 0.003, underwater_amount)

	if is_instance_valid(_low_pass):
		_low_pass.cutoff_hz = lerpf(20500.0, 1450.0, underwater_amount)


func _build_overlay() -> void:
	var overlay_layer := CanvasLayer.new()
	overlay_layer.name = "UnderwaterPostProcess"
	overlay_layer.layer = 5
	add_child(overlay_layer)

	var overlay := ColorRect.new()
	overlay.name = "ColdWaterOverlay"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_material = ShaderMaterial.new()
	_overlay_material.shader = OVERLAY_SHADER
	_overlay_material.set_shader_parameter("underwater_amount", 0.0)
	overlay.material = _overlay_material
	overlay_layer.add_child(overlay)


func _setup_audio_filter() -> void:
	var master_bus := AudioServer.get_bus_index("Master")
	if master_bus < 0:
		return
	_low_pass = AudioEffectLowPassFilter.new()
	_low_pass.cutoff_hz = 20500.0
	_low_pass.resonance = 0.55
	AudioServer.add_bus_effect(master_bus, _low_pass)


func _exit_tree() -> void:
	if not is_instance_valid(_low_pass):
		return
	var master_bus := AudioServer.get_bus_index("Master")
	if master_bus >= 0:
		for index in range(AudioServer.get_bus_effect_count(master_bus) - 1, -1, -1):
			if AudioServer.get_bus_effect(master_bus, index) == _low_pass:
				AudioServer.remove_bus_effect(master_bus, index)
				break
	_low_pass = null
