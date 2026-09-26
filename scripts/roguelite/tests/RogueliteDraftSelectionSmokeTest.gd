extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var run = root.get_node("RogueliteRun")
	run.start_new_run()
	run._run_state["stage"] = "draft"
	run._run_state["draft_picks_remaining"] = 1
	run._run_state["draft_choices"] = [
		{"id": "a", "effect": {"type": "grant_passive", "passive_id": "test_a"}},
		{"id": "b", "effect": {"type": "grant_passive", "passive_id": "test_b"}},
		{"id": "c", "effect": {"type": "grant_passive", "passive_id": "test_c"}},
	]
	var scene = load("res://scenes/roguelite/RogueliteDraftScene.tscn").instantiate()
	root.add_child(scene)
	scene._on_choice_selected("a")
	await process_frame
	assert(scene._choice_row.get_child_count() == 3)
	assert(scene._selected_choice_id == "a")
	assert(run.get_selected_passive_ids().has("test_a"))
	assert(not scene._choice_row.get_child(0)._pick_button.disabled)
	scene._on_choice_selected("b")
	await process_frame
	assert(scene._selected_choice_id == "b")
	assert(not run.get_selected_passive_ids().has("test_a"))
	assert(run.get_selected_passive_ids().has("test_b"))
	assert(scene._choice_row.get_child_count() == 3)
	scene._on_choice_selected("b")
	await process_frame
	assert(scene._selected_choice_id == "")
	assert(run.get_draft_picks_remaining() == 1)
	assert(not run.get_selected_passive_ids().has("test_b"))
	assert(scene._confirm_button.disabled)
	var ui = load("res://scenes/ui/BattleUI.tscn").instantiate()
	root.add_child(ui)
	ui._ensure_debug_force_result_buttons()
	await process_frame
	assert(not ui._btn_passives.get_global_rect().intersects(ui._btn_debug_force_victory.get_global_rect()))
	ui.queue_free()
	scene.queue_free()
	await process_frame
	print("[RogueliteDraftSelectionSmokeTest] PASS")
	quit()
