extends RefCounted
## Shared campaign flags. QA injects an isolated path through the SceneTree;
## normal games keep using the player's existing expedition save.
static func persistent(tree: SceneTree) -> bool:
	return OS.get_cmdline_user_args().is_empty() or tree.has_meta("campaign_test_save")

static func save_path(tree: SceneTree) -> String:
	return str(tree.get_meta("campaign_test_save","user://expeditions.cfg"))

static func load_flags(tree: SceneTree) -> Dictionary:
	if tree.has_meta("practice_progress"): return tree.get_meta("practice_progress")
	var flags := {"tutorial":false,"rescued":false,"polynyas":false,"pier":false,"echo":false,"strait":false,"aurora":false}
	if not persistent(tree): return flags
	var config := ConfigFile.new()
	if config.load(save_path(tree))==OK:
		flags.tutorial=bool(config.get_value("campaign","tutorial",false))
		flags.rescued=bool(config.get_value("campaign","rescued",false))
		flags.polynyas=bool(config.get_value("campaign","polynyas",false))
		flags.pier=bool(config.get_value("campaign","pier",false))
		flags.echo=bool(config.get_value("campaign","echo",false))
		flags.strait=bool(config.get_value("campaign","strait",false))
		flags.aurora=bool(config.get_value("campaign","aurora",false))
	return flags

static func save_flags(tree: SceneTree, tutorial: bool, rescued: bool, polynyas: bool=false, pier: bool=false, echo: bool=false, strait: bool=false, aurora: bool=false) -> Error:
	if tree.has_meta("practice_progress"):
		var previous: Dictionary = tree.get_meta("practice_progress")
		tree.set_meta("practice_progress", {
			"tutorial": tutorial,
			"rescued": rescued,
			"polynyas": rescued and (polynyas or previous.get("polynyas",false)),
			"pier": rescued and (pier or previous.get("pier",false)),
			"echo": rescued and (echo or previous.get("echo",false)),
			"strait": rescued and (strait or previous.get("strait",false)),
			"aurora": rescued and (aurora or previous.get("aurora",false)),
		})
		return OK
	if not persistent(tree): return OK
	var config := ConfigFile.new()
	config.load(save_path(tree))
	config.set_value("campaign","tutorial",tutorial)
	config.set_value("campaign","rescued",rescued)
	if polynyas or not rescued:
		config.set_value("campaign","polynyas",polynyas)
	if pier or not rescued:
		config.set_value("campaign","pier",pier)
	if echo or not rescued:
		config.set_value("campaign","echo",echo)
	if strait or not rescued:
		config.set_value("campaign","strait",strait)
	if aurora or not rescued:
		config.set_value("campaign","aurora",aurora)
	var result := config.save(save_path(tree))
	if result!=OK: push_warning("Could not save campaign progress: %s" % error_string(result))
	return result
