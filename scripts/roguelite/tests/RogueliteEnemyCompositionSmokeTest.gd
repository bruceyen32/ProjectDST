extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var run = get_root().get_node_or_null("RogueliteRun")
	assert(run != null, "RogueliteRun autoload is required")
	run.start_new_run()
	var nodes: Array = run._run_state.get("run_nodes", [])
	var themes: Array = run._run_state.get("run_theme_ids", [])
	assert(themes.size() == 3, "run has three theme arcs")
	for node in nodes:
		if typeof(node) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = node
		var node_type := String(row.get("type", ""))
		if node_type not in ["battle", "elite", "boss"]:
			continue
		assert(not String(row.get("battle_profile_id", "")).is_empty(), "combat node has a battle profile")
		assert(not (row.get("enemy_type_tags", []) as Array).is_empty(), "combat node exposes enemy type intel")
		assert(not String(row.get("primary_surface", "")).is_empty(), "combat node declares a primary surface")
		var theme_id := String(row.get("theme_id", ""))
		if theme_id == "sunken_marsh":
			assert(String(row.get("primary_surface")) == "water", "marsh guarantees water")
		elif theme_id == "ember_procession":
			assert(String(row.get("primary_surface")) == "fire", "ember guarantees fire")
		elif theme_id == "clockwork_choir":
			assert(String(row.get("primary_surface")) == "water", "clockwork presents conductive water")
	_check_surface_contract(run, "marsh_waterline", "water", 4)
	_check_surface_contract(run, "clockwork_overload", "water", 6)
	_check_surface_contract(run, "ember_sparkpack", "fire", 9)
	_check_surface_contract(run, "frostbreak_shells", "ice", 9)
	for theme_id in ["ashen_siege", "sunken_marsh", "chain_crucible", "clockwork_choir", "ruin_reclaimer", "ember_procession", "frostbreak_reach"]:
		var first_profile: String = run._pick_profile_for_theme(theme_id, "battle", 13)
		var second_profile: String = run._pick_profile_for_theme(theme_id, "battle", 14)
		var third_profile: String = run._pick_profile_for_theme(theme_id, "battle", 15)
		assert(first_profile != "" and second_profile != "", "theme has normal encounter coverage: %s" % theme_id)
		assert(first_profile != second_profile, "theme alternates normal encounter compositions: %s" % theme_id)
		assert(not [first_profile, second_profile].has(third_profile), "theme has three distinct normal encounter compositions: %s" % theme_id)
	print("[RogueliteEnemyCompositionSmokeTest] PASS")
	quit(0)

func _check_surface_contract(run, profile_id: String, expected_surface: String, floor: int) -> void:
	var profile: Dictionary = (run._mode_data.get("battle_profiles", {}) as Dictionary).get(profile_id, {}) as Dictionary
	assert(not profile.is_empty(), "profile exists: %s" % profile_id)
	var payload: Dictionary = run._build_random_map_payload({"type": "battle", "floor": floor, "theme_id": "sunken_marsh"}, profile)
	var tiles: Array = payload.get("area_tile_cache", [])
	assert(not tiles.is_empty(), "map tiles generated: %s" % profile_id)
	var found := false
	for tile in tiles:
		if typeof(tile) == TYPE_DICTIONARY and String((tile as Dictionary).get("surface_id", "")) == expected_surface:
			found = true
			break
	assert(found, "primary surface generated: %s" % profile_id)
