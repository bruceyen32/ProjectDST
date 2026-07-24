class_name LevelEditorRandomGeneratorLogic
extends RefCounted

static func load_rng_settings(scene) -> void:
	# Fallback defaults if config file is missing or malformed.
	var labels: Array = ["Easy", "Normal", "Hard", "V.Hard"]
	var counts: Array = [2, 3, 4, 5]
	var default_idx: int = 1

	var cfg := ConfigFile.new()
	var err: int = cfg.load(scene.RNG_SETTINGS_CFG)
	if err == OK:
		var cfg_labels: Array = cfg.get_value("difficulty", "labels", labels)
		var cfg_counts: Array = cfg.get_value("difficulty", "enemy_counts", counts)
		default_idx = int(cfg.get_value("difficulty", "default_index", default_idx))
		if cfg_labels.size() == cfg_counts.size() and not cfg_labels.is_empty():
			labels = cfg_labels
			counts = cfg_counts
	else:
		scene.push_warning("[RNG] Could not load settings file: %s" % scene.RNG_SETTINGS_CFG)

	scene._rng_difficulty_defs.clear()
	for i in range(mini(labels.size(), counts.size())):
		var label: String = String(labels[i]).strip_edges()
		var count: int = maxi(0, int(counts[i]))
		if label.is_empty():
			continue
		scene._rng_difficulty_defs.append({"label": label, "count": count})

	if scene._rng_difficulty_defs.is_empty():
		scene._rng_difficulty_defs = [
			{"label": "Easy", "count": 2},
			{"label": "Normal", "count": 3},
			{"label": "Hard", "count": 4},
			{"label": "V.Hard", "count": 5},
		]

	scene._rng_default_difficulty_idx = clampi(default_idx, 0, scene._rng_difficulty_defs.size() - 1)

static func get_selected_enemy_count(scene) -> int:
	if scene._rng_difficulty_defs.is_empty():
		return 3
	if scene._rng_difficulty_option == null:
		return int(scene._rng_difficulty_defs[scene._rng_default_difficulty_idx]["count"])
	var idx: int = clampi(scene._rng_difficulty_option.get_selected(), 0, scene._rng_difficulty_defs.size() - 1)
	return int(scene._rng_difficulty_defs[idx]["count"])

static func get_selected_difficulty_index(scene) -> int:
	if scene._rng_difficulty_defs.is_empty():
		return 1
	if scene._rng_difficulty_option == null:
		return scene._rng_default_difficulty_idx
	return clampi(scene._rng_difficulty_option.get_selected(), 0, scene._rng_difficulty_defs.size() - 1)

static func filter_existing_unit_ids(scene, ids: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for unit_id in ids:
		if scene._unit_data_by_id.has(unit_id):
			result.append(unit_id)
	return result

static func build_enemy_template(frontline: Array[String], skirmish: Array[String], ranged: Array[String], artillery: Array[String], roles: Array[String], count: int) -> Array[String]:
	var result: Array[String] = []
	for role in roles:
		if result.size() >= count:
			break
		var pool: Array[String] = []
		match role:
			"frontline":
				pool = frontline
			"skirmish":
				pool = skirmish
			"ranged":
				pool = ranged
			"artillery":
				pool = artillery
		if pool.is_empty():
			continue
		result.append(pool[randi() % pool.size()])
	return result

static func build_random_enemy_ids(scene, count: int) -> Array[String]:
	var frontline: Array[String] = filter_existing_unit_ids(scene, [
		"enemy_warrior",
		"enemy_goblin_shieldbearer",
	])
	var skirmish: Array[String] = filter_existing_unit_ids(scene, [
		"enemy_goblin_raider",
		"enemy_goblin_berserker",
		"enemy_goblin_beast_tamer",
	])
	var ranged: Array[String] = filter_existing_unit_ids(scene, [
		"enemy_archer_fast",
		"enemy_archer_scout",
		"enemy_goblin_slinger",
	])
	var artillery: Array[String] = filter_existing_unit_ids(scene, [
		"enemy_goblin_bomber",
	])
	var all_regulars: Array[String] = []
	all_regulars.append_array(frontline)
	all_regulars.append_array(skirmish)
	all_regulars.append_array(ranged)
	all_regulars.append_array(artillery)
	if all_regulars.is_empty():
		return []

	var difficulty_idx: int = get_selected_difficulty_index(scene)
	var result: Array[String] = []

	match difficulty_idx:
		0:
			result.append_array(build_enemy_template(frontline, skirmish, ranged, artillery, ["frontline", "skirmish", "ranged", "artillery"], count))
		1:
			result.append_array(build_enemy_template(frontline, skirmish, ranged, artillery, ["frontline", "frontline", "skirmish", "skirmish", "ranged", "artillery"], count))
		2:
			result.append_array(build_enemy_template(frontline, skirmish, ranged, artillery, ["frontline", "frontline", "skirmish", "skirmish", "ranged", "ranged", "artillery", "artillery"], count))
		_:
			result.append_array(build_enemy_template(frontline, skirmish, ranged, artillery, ["frontline", "frontline", "skirmish", "skirmish", "skirmish", "ranged", "ranged", "artillery", "artillery"], count))

	while result.size() < count:
		result.append(all_regulars[randi() % all_regulars.size()])
	return result

static func configure_generator(scene, gen) -> void:
	gen.map_width        = int(scene._rng_width_input.value)
	gen.map_height       = int(scene._rng_height_input.value)
	gen.max_elevation    = int(scene._rng_max_elev_input.value)
	gen.base_height      = int(scene._rng_base_height_input.value)
	gen.hill_density     = scene._rng_hill_density_input.value / 100.0
	gen.hill_dispersion   = scene._rng_hill_dispersion_input.value / 100.0
	gen.valley_density   = scene._rng_valley_density_input.value / 100.0
	gen.cliffiness       = scene._rng_cliffiness_input.value / 100.0
	gen.allow_obstacles  = scene._rng_allow_obstacle_check.button_pressed
	gen.obstacle_density = scene._rng_obstacle_density_input.value / 100.0
	gen.ramp_density     = scene._rng_extra_ramp_input.value / 100.0
	gen.surface_coverage = scene._rng_surface_coverage_input.value / 100.0
	gen.cluster_strength = scene._rng_cluster_input.value / 100.0
	gen.attack_direction = scene._rng_attack_dir_option.get_selected_id()
	var surfaces: Array[String] = []
	for surface_id in scene._rng_surface_checks.keys():
		if scene._rng_surface_checks[surface_id].button_pressed:
			surfaces.append(surface_id)
	gen.allowed_surfaces = surfaces

static func generate_terrain_only(scene) -> void:
	var gen = scene.RandomMapGeneratorScript.new()
	configure_generator(scene, gen)
	# Four base classes
	var player_ids: Array[String] = ["player_eir", "player_lena", "player_sister_lyra", "player_kade"]
	var enemy_count: int = get_selected_enemy_count(scene)
	var enemy_ids: Array[String] = build_random_enemy_ids(scene, enemy_count)
	gen.player_unit_ids = player_ids
	gen.enemy_unit_ids  = enemy_ids
	var original_path: String = scene.level_config.resource_path if scene.level_config != null else ""
	if scene.level_config == null:
		scene.level_config = LevelConfigData.new()
	gen.apply_new_terrain(scene.level_config)
	if not original_path.is_empty() and scene.level_config.resource_path.is_empty():
		scene.level_config.take_over_path(original_path)
	# Re-stamp any recorded prefabs on top of the new terrain.
	if scene._rng_keep_prefabs_check != null and scene._rng_keep_prefabs_check.button_pressed:
		for record in scene._placed_prefab_records:
			scene._paint_prefab_from_record(record)
	scene._apply_level_and_redraw()
	scene._center_camera_to_map()
	scene._refresh_spawn_preview_units()
	print("[RNG] Terrain generated %dx%d." % [gen.map_width, gen.map_height])

static func randomize_surfaces_only(scene) -> void:
	if scene.level_config == null:
		scene.push_warning("[RNG] No level_config to apply surfaces to.")
		return
	var gen = scene.RandomMapGeneratorScript.new()
	configure_generator(scene, gen)
	gen.apply_new_surfaces(scene.level_config)
	scene._apply_level_and_redraw()
	print("[RNG] Surfaces randomized.")

static func place_ramps_only(scene) -> void:
	if scene.level_config == null:
		scene.push_warning("[RNG] No level_config to place ramps on.")
		return
	var gen = scene.RandomMapGeneratorScript.new()
	configure_generator(scene, gen)
	gen.apply_new_ramps(scene.level_config)
	scene._apply_level_and_redraw()
	print("[RNG] Ramps placed.")

static func generate_and_apply_random_map(scene) -> void:
	var gen = scene.RandomMapGeneratorScript.new()
	configure_generator(scene, gen)
	# Four base classes
	var player_ids: Array[String] = ["player_eir", "player_lena", "player_sister_lyra", "player_kade"]
	var enemy_count: int = get_selected_enemy_count(scene)
	var enemy_ids: Array[String] = build_random_enemy_ids(scene, enemy_count)
	gen.player_unit_ids = player_ids
	gen.enemy_unit_ids  = enemy_ids
	var original_path: String = scene.level_config.resource_path if scene.level_config != null else ""
	var new_config: LevelConfigData = gen.generate()
	if not original_path.is_empty():
		new_config.take_over_path(original_path)
	scene.level_config = new_config
	# Re-stamp any recorded prefabs on top of the new terrain.
	if scene._rng_keep_prefabs_check != null and scene._rng_keep_prefabs_check.button_pressed:
		for record in scene._placed_prefab_records:
			scene._paint_prefab_from_record(record)
	scene._apply_level_and_redraw()
	scene._center_camera_to_map()
	scene._refresh_spawn_preview_units()
	print("[RNG] Full map generated %dx%d." % [gen.map_width, gen.map_height])
