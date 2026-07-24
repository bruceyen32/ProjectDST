class_name LevelEditorRandomGeneratorSection
extends RefCounted

static func build_random_gen_section(scene, root: VBoxContainer) -> void:
	var sep = HSeparator.new()
	root.add_child(sep)

	var title = Label.new()
	title.text = "Random Map Generator"
	title.add_theme_font_size_override("font_size", 14)
	root.add_child(title)

	# Map size row.
	var size_row = HBoxContainer.new()
	root.add_child(size_row)
	var w_label = Label.new()
	w_label.text = "W"
	size_row.add_child(w_label)
	scene._rng_width_input = SpinBox.new()
	scene._rng_width_input.min_value = 5
	scene._rng_width_input.max_value = 60
	scene._rng_width_input.step = 1
	scene._rng_width_input.value = 12
	scene._rng_width_input.custom_minimum_size = Vector2(64, 0)
	size_row.add_child(scene._rng_width_input)
	var h_label = Label.new()
	h_label.text = " H"
	size_row.add_child(h_label)
	scene._rng_height_input = SpinBox.new()
	scene._rng_height_input.min_value = 5
	scene._rng_height_input.max_value = 60
	scene._rng_height_input.step = 1
	scene._rng_height_input.value = 12
	scene._rng_height_input.custom_minimum_size = Vector2(64, 0)
	size_row.add_child(scene._rng_height_input)
	var elev_label2 = Label.new()
	elev_label2.text = " MaxElev"
	size_row.add_child(elev_label2)
	scene._rng_max_elev_input = SpinBox.new()
	scene._rng_max_elev_input.min_value = 0
	scene._rng_max_elev_input.max_value = 6
	scene._rng_max_elev_input.step = 1
	scene._rng_max_elev_input.value = 3
	scene._rng_max_elev_input.custom_minimum_size = Vector2(52, 0)
	size_row.add_child(scene._rng_max_elev_input)

	# Base height row.
	var base_h_row = HBoxContainer.new()
	root.add_child(base_h_row)
	var base_h_label = Label.new()
	base_h_label.text = "BaseH"
	base_h_row.add_child(base_h_label)
	scene._rng_base_height_input = SpinBox.new()
	scene._rng_base_height_input.min_value = 0
	scene._rng_base_height_input.max_value = 5
	scene._rng_base_height_input.step = 1
	scene._rng_base_height_input.value = 0
	scene._rng_base_height_input.custom_minimum_size = Vector2(52, 0)
	base_h_row.add_child(scene._rng_base_height_input)

	# Obstacle row.
	var obs_row = HBoxContainer.new()
	root.add_child(obs_row)
	scene._rng_allow_obstacle_check = CheckBox.new()
	scene._rng_allow_obstacle_check.text = "Obstacles"
	scene._rng_allow_obstacle_check.button_pressed = false
	scene._rng_allow_obstacle_check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	obs_row.add_child(scene._rng_allow_obstacle_check)
	var obs_pct_label = Label.new()
	obs_pct_label.text = "Density%"
	obs_row.add_child(obs_pct_label)
	scene._rng_obstacle_density_input = SpinBox.new()
	scene._rng_obstacle_density_input.min_value = 0
	scene._rng_obstacle_density_input.max_value = 50
	scene._rng_obstacle_density_input.step = 5
	scene._rng_obstacle_density_input.value = 12
	scene._rng_obstacle_density_input.custom_minimum_size = Vector2(68, 0)
	obs_row.add_child(scene._rng_obstacle_density_input)

	# Highland density row.
	var hill_row = HBoxContainer.new()
	root.add_child(hill_row)
	var hill_label = Label.new()
	hill_label.text = "Highland%"
	hill_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hill_row.add_child(hill_label)
	scene._rng_hill_density_input = SpinBox.new()
	scene._rng_hill_density_input.min_value = 10
	scene._rng_hill_density_input.max_value = 100
	scene._rng_hill_density_input.step = 10
	scene._rng_hill_density_input.value = 50
	scene._rng_hill_density_input.custom_minimum_size = Vector2(68, 0)
	hill_row.add_child(scene._rng_hill_density_input)

	# Highland dispersion row.
	var disp_row = HBoxContainer.new()
	root.add_child(disp_row)
	var disp_label = Label.new()
	disp_label.text = "Dispersion%"
	disp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	disp_row.add_child(disp_label)
	scene._rng_hill_dispersion_input = SpinBox.new()
	scene._rng_hill_dispersion_input.min_value = 0
	scene._rng_hill_dispersion_input.max_value = 100
	scene._rng_hill_dispersion_input.step = 10
	scene._rng_hill_dispersion_input.value = 50
	scene._rng_hill_dispersion_input.custom_minimum_size = Vector2(68, 0)
	disp_row.add_child(scene._rng_hill_dispersion_input)

	# Valley density row.
	var valley_row = HBoxContainer.new()
	root.add_child(valley_row)
	var valley_label = Label.new()
	valley_label.text = "Valley%"
	valley_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	valley_row.add_child(valley_label)
	scene._rng_valley_density_input = SpinBox.new()
	scene._rng_valley_density_input.min_value = 0
	scene._rng_valley_density_input.max_value = 100
	scene._rng_valley_density_input.step = 10
	scene._rng_valley_density_input.value = 0
	scene._rng_valley_density_input.custom_minimum_size = Vector2(68, 0)
	valley_row.add_child(scene._rng_valley_density_input)

	# Cliffiness row.
	var cliffiness_row = HBoxContainer.new()
	root.add_child(cliffiness_row)
	var cliffiness_label = Label.new()
	cliffiness_label.text = "Cliffiness%"
	cliffiness_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cliffiness_row.add_child(cliffiness_label)
	scene._rng_cliffiness_input = SpinBox.new()
	scene._rng_cliffiness_input.min_value = 0
	scene._rng_cliffiness_input.max_value = 100
	scene._rng_cliffiness_input.step = 5
	scene._rng_cliffiness_input.value = 20
	scene._rng_cliffiness_input.custom_minimum_size = Vector2(68, 0)
	cliffiness_row.add_child(scene._rng_cliffiness_input)

	# Extra ramps row.
	var extra_ramp_row = HBoxContainer.new()
	root.add_child(extra_ramp_row)
	var extra_ramp_label = Label.new()
	extra_ramp_label.text = "Ramp Density%"
	extra_ramp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	extra_ramp_row.add_child(extra_ramp_label)
	scene._rng_extra_ramp_input = SpinBox.new()
	scene._rng_extra_ramp_input.min_value = 0
	scene._rng_extra_ramp_input.max_value = 100
	scene._rng_extra_ramp_input.step = 10
	scene._rng_extra_ramp_input.value = 60
	scene._rng_extra_ramp_input.custom_minimum_size = Vector2(68, 0)
	extra_ramp_row.add_child(scene._rng_extra_ramp_input)

	# Surface coverage row.
	var surf_cov_row = HBoxContainer.new()
	root.add_child(surf_cov_row)
	var surf_cov_label = Label.new()
	surf_cov_label.text = "Surface Coverage%"
	surf_cov_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	surf_cov_row.add_child(surf_cov_label)
	scene._rng_surface_coverage_input = SpinBox.new()
	scene._rng_surface_coverage_input.min_value = 0
	scene._rng_surface_coverage_input.max_value = 100
	scene._rng_surface_coverage_input.step = 5
	scene._rng_surface_coverage_input.value = 25
	scene._rng_surface_coverage_input.custom_minimum_size = Vector2(68, 0)
	surf_cov_row.add_child(scene._rng_surface_coverage_input)

	# Cluster strength row.
	var cluster_row = HBoxContainer.new()
	root.add_child(cluster_row)
	var cluster_label = Label.new()
	cluster_label.text = "Cluster Strength%"
	cluster_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cluster_row.add_child(cluster_label)
	scene._rng_cluster_input = SpinBox.new()
	scene._rng_cluster_input.min_value = 0
	scene._rng_cluster_input.max_value = 100
	scene._rng_cluster_input.step = 5
	scene._rng_cluster_input.value = 80
	scene._rng_cluster_input.custom_minimum_size = Vector2(68, 0)
	cluster_row.add_child(scene._rng_cluster_input)

	# Attack direction row.
	var dir_row = HBoxContainer.new()
	root.add_child(dir_row)
	var dir_label = Label.new()
	dir_label.text = "Attack Dir"
	dir_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dir_row.add_child(dir_label)
	scene._rng_attack_dir_option = OptionButton.new()
	scene._rng_attack_dir_option.add_item("S → N",  0)
	scene._rng_attack_dir_option.add_item("N → S",  1)
	scene._rng_attack_dir_option.add_item("W → E",  2)
	scene._rng_attack_dir_option.add_item("E → W",  3)
	scene._rng_attack_dir_option.add_item("SW → NE", 4)
	scene._rng_attack_dir_option.add_item("NE → SW", 5)
	scene._rng_attack_dir_option.add_item("SE → NW", 6)
	scene._rng_attack_dir_option.add_item("NW → SE", 7)
	scene._rng_attack_dir_option.add_item("Random",  8)
	scene._rng_attack_dir_option.select(8)
	scene._rng_attack_dir_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dir_row.add_child(scene._rng_attack_dir_option)

	# Surface type checkboxes.
	var surf_title = Label.new()
	surf_title.text = "Allowed Surfaces:"
	root.add_child(surf_title)
	var surf_grid = GridContainer.new()
	surf_grid.columns = 3
	root.add_child(surf_grid)
	scene._rng_surface_checks = {}
	var available_surfs = scene._get_available_surface_ids()
	for surface_id in available_surfs:
		if surface_id == "none":
			continue
		var cb = CheckBox.new()
		cb.text = surface_id
		cb.button_pressed = surface_id == "oil" or surface_id == "water"
		surf_grid.add_child(cb)
		scene._rng_surface_checks[surface_id] = cb

	# Difficulty row.
	var diff_row = HBoxContainer.new()
	root.add_child(diff_row)
	var diff_label = Label.new()
	diff_label.text = "Difficulty"
	diff_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diff_row.add_child(diff_label)
	scene._rng_difficulty_option = OptionButton.new()
	for i in range(scene._rng_difficulty_defs.size()):
		var d: Dictionary = scene._rng_difficulty_defs[i]
		scene._rng_difficulty_option.add_item("%s (%d)" % [String(d["label"]), int(d["count"])], i)
	scene._rng_difficulty_option.select(scene._rng_default_difficulty_idx)
	scene._rng_difficulty_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diff_row.add_child(scene._rng_difficulty_option)

	root.add_child(HSeparator.new())

	# Action buttons.
	scene._rng_keep_prefabs_check = CheckBox.new()
	scene._rng_keep_prefabs_check.text = "保留已放置的 Prefab"
	scene._rng_keep_prefabs_check.button_pressed = true
	scene._rng_keep_prefabs_check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(scene._rng_keep_prefabs_check)

	var row1 = HBoxContainer.new()
	root.add_child(row1)

	var terrain_btn = Button.new()
	terrain_btn.text = "Gen Terrain"
	terrain_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	terrain_btn.pressed.connect(scene._generate_terrain_only)
	row1.add_child(terrain_btn)

	var surface_btn = Button.new()
	surface_btn.text = "Rand Surfaces"
	surface_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	surface_btn.pressed.connect(scene._randomize_surfaces_only)
	row1.add_child(surface_btn)

	var ramp_btn = Button.new()
	ramp_btn.text = "Place Ramps"
	ramp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ramp_btn.pressed.connect(scene._place_ramps_only)
	row1.add_child(ramp_btn)

	var gen_all_btn = Button.new()
	gen_all_btn.text = "▶ Generate All"
	gen_all_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gen_all_btn.pressed.connect(scene._generate_and_apply_random_map)
	root.add_child(gen_all_btn)

	root.add_child(HSeparator.new())

	scene._show_connectivity_btn = CheckButton.new()
	scene._show_connectivity_btn.text = "Show Connectivity"
	scene._show_connectivity_btn.button_pressed = false
	scene._show_connectivity_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scene._show_connectivity_btn.toggled.connect(func(_v: bool) -> void: scene._update_connectivity_overlay())
	root.add_child(scene._show_connectivity_btn)
