extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var run = root.get_node("RogueliteRun")
	run.start_new_run()
	for row in run.get_tower_nodes():
		if row.get("status") == "available":
			run.select_tower_node(row.id)
			break
	var result: Dictionary = run.enter_selected_node()
	assert(result.get("ok", false))
	var battle = load(result.scene).instantiate()
	root.add_child(battle)
	current_scene = battle
	await create_timer(1.0).timeout
	var ui = battle.battle_ui
	assert(ui != null)
	assert(battle.camera.auto_fit_battlefield)
	assert(battle.camera.zoom.x >= battle.camera.min_zoom and battle.camera.zoom.x <= battle.camera.max_zoom)
	print("[CameraFit] initial zoom=%.3f radius=%d" % [battle.camera.zoom.x, battle._grid().map_radius])
	assert(battle.camera.projection_rotation_enabled)
	for unit in battle.units_layer.get_children():
		if unit is BattleUnit:
			assert(not unit.unit_name_label.visible)
	var named_unit: BattleUnit = battle.units_layer.get_child(0) as BattleUnit
	assert(battle._grid().get_unit_on_cell(named_unit.grid_pos) == named_unit, "battle units are registered on their grid cells")
	battle.input_handler._update_named_unit_at_world_position(battle._grid().to_global(battle._grid().cell_to_world(named_unit.grid_pos)))
	assert(named_unit.unit_name_label.visible, "hovering a unit cell reveals its name even beneath the HUD")
	battle.input_handler._update_named_unit_at_world_position(Vector2(99999, 99999))
	assert(not named_unit.unit_name_label.visible, "leaving the unit cell hides its name")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/battle_camera_fit.png")
	var grid = battle._grid()
	var origin := Vector2i.ZERO
	grid.set_cell_surface(origin, "fire")
	var reserved := {}
	for cell in grid.get_all_cells():
		reserved[cell] = true
	assert(battle._find_nearby_clean_spawn(origin, reserved) == origin, "no free alternatives preserves spawn")
	var neighbors: Array = grid.get_neighbors(origin)
	for neighbor in neighbors:
		if grid.is_valid_cell(neighbor) and grid.can_traverse(origin, neighbor):
			grid.clear_cell_surface(neighbor)
			reserved.erase(neighbor)
			assert(battle._find_nearby_clean_spawn(origin, reserved) == neighbor, "prefer clean unreserved neighbor")
			break
	run.debug_win_battle()
	ui._on_battle_ended("player")
	assert(not ui.btn_restart.visible)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	ui._on_victory_continue_input(click)
	assert(ui._draft_overlay == null, "victory-producing click must not skip result")
	await create_timer(0.4).timeout
	# Any click position is accepted once the short victory guard has elapsed.
	click.position = Vector2(30, 300)
	ui._on_victory_continue_input(click)
	await process_frame
	assert(is_instance_valid(ui._draft_overlay), "click anywhere opens draft")
	var overlay = ui._draft_overlay
	assert(current_scene == battle, "battle must not be replaced by draft scene")
	assert(battle.process_mode == Node.PROCESS_MODE_DISABLED)
	assert(overlay.get_node("Backdrop").color.a < 0.6)
	assert(overlay._choice_row.get_child_count() == run.get_draft_choices().size())
	ui._open_victory_draft()
	assert(ui._draft_overlay == overlay, "repeat click cannot create duplicate draft")
	await create_timer(0.4).timeout
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/battle_draft_overlay.png")
	overlay._on_abandon_pressed()
	await process_frame
	await process_frame
	assert(current_scene != battle, "finishing draft leaves the retained battle")
	assert(current_scene.process_mode != Node.PROCESS_MODE_DISABLED, "next scene is interactive")
	print("[RogueliteBattleDraftOverlaySmokeTest] PASS")
	quit()
