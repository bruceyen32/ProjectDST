extends SceneTree

class TestRun extends "res://scripts/roguelite/RogueliteRun.gd":
	var fail_save := false
	func _progress_store_path() -> String:
		return "res://.godot/progress-flags-test-profile.json"
	func _progress_checkpoint_path() -> String:
		return "res://.godot/progress-flags-test-checkpoint.json"
	func _load_persistent_state() -> void:
		pass
	func _save_persistent_state() -> void:
		if fail_save:
			_progress_save_ok = false
			return
		super._save_persistent_state()
	func clear_run_checkpoint() -> void:
		pass
	func save_run_checkpoint() -> Dictionary:
		return {"ok": true}
	func reload_test_profile() -> void:
		super._load_persistent_state()

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	TranslationServer.set_locale("zh_TW")
	root.size = Vector2i(1600, 900)
	var old := root.get_node("RogueliteRun")
	root.remove_child(old)
	old.free()
	var run := TestRun.new()
	run.name = "RogueliteRun"
	root.add_child(run)
	var bus := root.get_node("EventBus")
	bus.load_quest_state_snapshot({})
	run._persistent_state["seen_dialogue_ids"] = ["story.ch01.opening", "some.other.dialogue"]
	assert(run.get_progress_flag("story.ch01.opening"), "legacy history migrates without replay")
	var checkpoint := {"schema_version": 1, "run_state": {"seed": 12345, "stage": "tower"}, "quest_states": {}}
	var file := FileAccess.open(run._progress_checkpoint_path(), FileAccess.WRITE)
	file.store_string(JSON.stringify(checkpoint))
	file.close()
	var before_roster: Array = run._persistent_state.unlocked_hero_class_ids.duplicate()
	assert(run.set_progress_flag("story.ch01.opening", false).ok)
	assert(not run.has_seen_dialogue("story.ch01.opening", "profile"))
	assert(run.has_seen_dialogue("some.other.dialogue", "profile"))
	assert(run.set_progress_flag("quest.caravan.clue_count", 3).ok)
	var quests := {"caravan_search": {"state": "active", "stage": "tower_clue", "flags": ["heard_bell"]}}
	assert(run.apply_progress_snapshot(run.get_progress_flags(), quests).ok)
	assert(bus.has_quest_flag("caravan_search", "heard_bell"))
	file = FileAccess.open(run._progress_checkpoint_path(), FileAccess.READ)
	var updated: Dictionary = JSON.parse_string(file.get_as_text())
	assert(updated.run_state == JSON.parse_string(JSON.stringify(checkpoint.run_state)), "debug quest sync cannot change saved run data")
	assert(updated.quest_states == quests)
	assert(run._persistent_state.unlocked_hero_class_ids == before_roster)
	run._persistent_state = {}
	bus.load_quest_state_snapshot({})
	run.reload_test_profile()
	assert(run.get_progress_flag("quest.caravan.clue_count") == 3)
	assert(bus.get_quest_state("caravan_search").stage == "tower_clue")
	var previous: Dictionary = run.get_progress_snapshot()
	assert(not run.apply_progress_snapshot({"story.ch01.opening": "yes"}, {}).ok)
	assert(run.get_progress_snapshot() == previous, "invalid input must not mutate anything")
	run.fail_save = true
	assert(not run.set_progress_flag("story.ch01.opening", true).ok)
	assert(run.get_progress_snapshot() == previous, "write failure restores in-memory progress")
	run.fail_save = false
	var menu := root.get_node("ProgressDebugMenu")
	menu.open_menu()
	assert(paused and menu._surface.visible)
	menu._new_flag.text = "test.switch"
	menu._add_flag()
	menu._flag_controls["test.switch"].control.button_pressed = true
	menu.close_menu()
	menu.open_menu()
	assert(not menu._draft.flags.has("test.switch"), "closing discards uncommitted edits")
	menu._preset(0)
	assert(run.get_progress_snapshot() == previous, "preset edits are only a draft")
	menu._apply()
	assert(not run.get_progress_flag("story.ch01.opening"))
	menu._preset(3)
	menu._apply()
	assert(run.get_progress_flag("story.ch01.first_battle_cleared"))
	menu._undo()
	assert(not run.get_progress_flag("story.ch01.first_battle_cleared"))
	menu._preset(2)
	menu._apply()
	assert(run.get_progress_flag("story.ch01.first_departure"))
	assert(not run.get_progress_flag("story.ch01.first_battle"))
	menu._new_quest.text = "new_quest"
	menu._add_quest()
	menu._quest_controls.new_quest.stage.text = "meet_guard"
	menu._quest_controls.new_quest.flags.text = "saw_gate,heard_noise"
	menu._apply()
	assert(bus.has_quest_stage("new_quest", "meet_guard"))
	assert(bus.has_quest_flag("new_quest", "heard_noise"))
	menu._flag_controls["quest.caravan.clue_count"].control.text = "invalid-number"
	var saved_before: Dictionary = run.get_progress_snapshot()
	menu._apply()
	assert(run.get_progress_snapshot() == saved_before, "invalid numeric UI input cannot save")
	menu._refresh()
	if OS.get_cmdline_user_args().has("--capture"):
		await create_timer(0.2).timeout
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png("res://docs/design/progress-debug-menu-preview.png") == OK)
		menu._tabs.current_tab = 1
		await process_frame
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png("res://docs/design/progress-debug-quests-preview.png") == OK)
	menu.close_menu()
	assert(not paused)
	paused = true
	menu.open_menu()
	menu.close_menu()
	assert(paused, "pre-existing pause must be preserved")
	paused = false
	print("[ProgressFlagsSmokeTest] PASS: migration, persistence, validation, checkpoint sync, rollback, presets, quest editing, pause")
	quit()
