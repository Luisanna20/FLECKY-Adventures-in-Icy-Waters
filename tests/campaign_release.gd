extends SceneTree
func _initialize() -> void:
	var runner=load("res://scripts/qa/campaign_release.gd").new()
	root.add_child.call_deferred(runner)
