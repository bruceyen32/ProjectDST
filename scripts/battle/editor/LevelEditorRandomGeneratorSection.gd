class_name LevelEditorRandomGeneratorSection
extends RefCounted

static func build_random_gen_section(scene, root: VBoxContainer) -> void:
	var sep = HSeparator.new()
	root.add_child(sep)

	var title = Label.new()
	title.text = "Random Map Generator"
	title.add_theme_font_size_override("font_size", 14)
	root.add_child(title)

	# ── Map size + max elevation ───────────────────────────────────────────
	var size_row = HBoxContainer.new()
	root.add_child(size_row)
	scene._rng_hex_radius_input = SpinBox.new()
	scene._rng_hex_radius_input.min_value = 2
	scene._rng_hex_radius_input.max_value = 20
	scene._rng_hex_radius_input.step = 1
	scene._rng_hex_radius_input.value = 8
	scene._rng_hex_radius_input.custom_minimum_size = Vector2(56, 0)
	var r_label = Label.new()
	r_label.text = "Radius"
	size_row.add_child(r_label)
	size_row.add_child(scene._rng_hex_radius_input)
	var elev_label = Label.new()
	elev_label.text = " MaxElev"
	size_row.add_child(elev_label)
	scene._rng_max_elev_input = SpinBox.new()
	scene._rng_max_elev_input.min_value = 0
	scene._rng_max_elev_input.max_value = 6
	scene._rng_max_elev_input.step = 1
	scene._rng_max_elev_input.value = 2
	scene._rng_max_elev_input.custom_minimum_size = Vector2(52, 0)
	size_row.add_child(scene._rng_max_elev_input)

	# ── Base height ───────────────────────────────────────────────────────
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

	_add_sep(root)

	# ── Highland ───────────────────────────────────────────────────────────
	_add_spin_row(root, "Highland%", scene, "_rng_hill_density_input", 0, 100, 50, 10)
	_add_spin_row(root, "Dispersion%", scene, "_rng_hill_dispersion_input", 0, 100, 80, 10)
	_add_spin_row(root, "Blob Strength%", scene, "_rng_blob_strength_input", 10, 100, 50, 10)

	_add_sep(root)

	# ── Surface ────────────────────────────────────────────────────────────
	_add_spin_row(root, "Surface Coverage%", scene, "_rng_surface_coverage_input", 0, 100, 25, 5)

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

	_add_sep(root)

	# ── Difficulty ─────────────────────────────────────────────────────────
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

	_add_sep(root)

	# ── Action buttons ─────────────────────────────────────────────────────
	var gen_btn = Button.new()
	gen_btn.text = "▶ Generate All"
	gen_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gen_btn.pressed.connect(scene._generate_and_apply_random_map)
	root.add_child(gen_btn)

	var terrain_btn = Button.new()
	terrain_btn.text = "Gen Terrain Only"
	terrain_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	terrain_btn.pressed.connect(scene._generate_terrain_only)
	root.add_child(terrain_btn)

	var surface_btn = Button.new()
	surface_btn.text = "Rand Surfaces"
	surface_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	surface_btn.pressed.connect(scene._randomize_surfaces_only)
	root.add_child(surface_btn)

	_add_sep(root)

	scene._show_connectivity_btn = CheckButton.new()
	scene._show_connectivity_btn.text = "Show Connectivity"
	scene._show_connectivity_btn.button_pressed = false
	scene._show_connectivity_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scene._show_connectivity_btn.toggled.connect(func(_v: bool) -> void: scene._update_connectivity_overlay())
	root.add_child(scene._show_connectivity_btn)

static func _add_sep(parent: Control) -> void:
	var sep := HSeparator.new()
	parent.add_child(sep)

static func _add_spin_row(parent: Control, label_text: String, scene, var_name: String, min_val: float, max_val: float, default_val: float, step_val: float = 1.0) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	var sb := SpinBox.new()
	sb.min_value = min_val
	sb.max_value = max_val
	sb.step = step_val
	sb.value = default_val
	sb.custom_minimum_size = Vector2(68, 0)
	row.add_child(sb)
	scene.set(var_name, sb)
