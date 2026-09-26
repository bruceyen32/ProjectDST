extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var run = root.get_node("RogueliteRun")
	run.start_new_run()
	var unit_id: String = run.get_party_unit_ids()[0]
	var choice := {"id": "test_click", "effect": {"type": "grant_skill", "target_unit_id": unit_id, "skill_id": "test_new_skill"}}
	run._run_state["draft_choices"] = [choice]
	run._run_state["draft_picks_remaining"] = 1
	run._run_state["stage"] = "draft"
	var slots: Array = run.get_party_skill_slots(unit_id)
	var empty := slots.find("")
	assert(empty >= 0)
	var result: Dictionary = run.apply_draft_choice("test_click")
	assert(result.get("ok", false), "skill click automatically uses empty slot")
	assert(run.get_party_skill_slots(unit_id)[empty] == "test_new_skill")
	run._run_state["party_unit_states"][unit_id]["bonus_skill_ids"] = ["test_a", "test_b", "test_c", "test_d"]
	run._run_state["draft_choices"] = [choice]
	run._run_state["draft_picks_remaining"] = 1
	result = run.apply_draft_choice("test_click")
	assert(result.get("requires_slot_selection", false))
	assert(run.get_draft_picks_remaining() == 1)
	var scene = load("res://scenes/roguelite/RogueliteDraftScene.tscn").instantiate()
	root.add_child(scene)
	var card = scene._choice_row.get_child(0)
	assert(not card._pick_button.disabled, "new skills are clickable")
	assert(card._get_drag_data(Vector2.ZERO) == null, "draft cards no longer drag")
	scene._on_choice_selected("test_click")
	var picker: AcceptDialog
	for child in scene.get_children():
		if child is AcceptDialog and not child is ConfirmationDialog:
			picker = child
	assert(picker != null and picker.visible)
	picker.hide()
	picker.emit_signal("canceled")
	assert(run.get_draft_picks_remaining() == 1, "cancel does not consume reward")
	result = run.apply_draft_choice_to_skill_slot("test_click", unit_id, 2)
	assert(result.get("requires_overwrite_confirm", false))
	result = run.apply_draft_choice_to_skill_slot("test_click", unit_id, 2, true)
	assert(result.get("ok", false))
	assert(run.get_party_skill_slots(unit_id)[2] == "test_new_skill")
	run._run_state["draft_choices"] = [{"id": "test_passive", "effect": {"type": "grant_passive", "passive_id": "test_passive_new"}}]
	run._run_state["draft_picks_remaining"] = 1
	result = run.apply_draft_choice("test_passive")
	assert(result.get("ok", false))
	assert(run.get_selected_passive_ids().has("test_passive_new"))
	var full: Array[String] = []
	for i in range(run.get_team_passive_slot_count()):
		full.append("test_passive_%d" % i)
	run._run_state["team_passive_ids"] = full
	run._run_state["draft_choices"] = [{"id": "test_passive", "effect": {"type": "grant_passive", "passive_id": "test_passive_new"}}]
	run._run_state["draft_picks_remaining"] = 1
	result = run.apply_draft_choice("test_passive")
	assert(result.get("requires_passive_selection", false))
	assert(run.get_draft_picks_remaining() == 1)
	scene._confirm_passive_replacement("test_passive", full[0], full[0])
	var confirmation: ConfirmationDialog
	for child in scene.get_children():
		if child is ConfirmationDialog and child != scene._overwrite_dialog:
			confirmation = child
	assert(confirmation != null)
	assert(run.get_selected_passive_ids().has(full[0]), "opening confirmation does not remove passive")
	confirmation.hide()
	confirmation.emit_signal("confirmed")
	assert(run.get_selected_passive_ids().has("test_passive_new"))
	assert(not run.get_selected_passive_ids().has(full[0]))
	assert(run.get_draft_picks_remaining() == 0)
	scene.queue_free()
	await process_frame
	print("[RogueliteClickDraftSmokeTest] PASS")
	quit()
