extends SceneTree
## Real scenes and real payload generation; never modifies the player's saves.

class MemoryRun extends "res://scripts/roguelite/RogueliteRun.gd":
	func _load_persistent_state() -> void:
		_persistent_state = {}
	func _save_persistent_state() -> void:
		pass
	func clear_run_checkpoint() -> void:
		pass
	func save_run_checkpoint() -> Dictionary:
		return {"ok": true}

const Story = preload("res://scripts/dialogue/ChapterOneStory.gd")
const BASE := "res://scenes/roguelite/RogueliteMagicalSpaceScene.tscn"
const BATTLE := "res://scenes/battle/AreaNodeEncounterBattleScene.tscn"

func _initialize() -> void:
	call_deferred("_run")

func _capture(filename: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"): return
	await create_timer(0.65).timeout
	await RenderingServer.frame_post_draw
	assert(root.get_texture().get_image().save_png("res://docs/design/" + filename + ".png") == OK)

func _enemies(scene) -> int:
	var count := 0
	for unit in scene.units_layer.get_children():
		if unit.data.team == 1: count += 1
	return count

func _run() -> void:
	TranslationServer.set_locale("zh_TW")
	root.size = Vector2i(1600, 900)
	var old_run := root.get_node("RogueliteRun")
	root.remove_child(old_run)
	old_run.free()
	var run := MemoryRun.new()
	run.name = "RogueliteRun"
	root.add_child(run)
	assert(Story.lines("opening").size() > 30)
	assert(Story.lines("first_departure").size() == 14)
	assert(Story.lines("first_battle").size() == 15)
	for line in Story.lines("first_battle"):
		assert(line.speaker_id != "$narrator")
	assert(change_scene_to_file(BASE) == OK)
	await process_frame
	await process_frame
	var base = current_scene
	assert(base._story_busy and base._story_dialogue.is_playing())
	assert(not base._story_dialogue._speaker_label.visible)
	assert(base._story_dialogue._body_label.has_theme_font_override("font"))
	await _capture("chapter01-opening-preview")
	base._story_dialogue._next()
	assert(base._story_dialogue._speaker_label.visible)
	assert(not base._story_dialogue._body_label.has_theme_font_override("font"))
	base._story_dialogue.dismiss()
	assert(run.has_seen_dialogue("story.ch01.opening", "profile"))
	assert(run.can_depart_town())
	base._on_depart_pressed()
	assert(base._story_dialogue.is_playing())
	assert(current_scene == base, "departure waits for the story")
	base._story_dialogue.dismiss()
	assert(run.has_seen_dialogue("story.ch01.first_departure", "profile"))
	await process_frame
	await process_frame
	assert(current_scene.scene_file_path == "res://scenes/roguelite/RogueliteTowerScene.tscn")
	assert(change_scene_to_file(BASE) == OK)
	await process_frame
	await process_frame
	assert(not current_scene._story_busy, "returning to the base must not replay opening")
	var node := {"id": "story_test", "type": "battle", "floor": 1}
	var payload: Dictionary = run._build_battle_payload(node)
	run._run_state["seed"] = 98765
	var second: Dictionary = run._build_battle_payload(node)
	for key in ["area_tile_cache", "player_spawn_cache", "enemy_spawn_cache", "battle_seed"]:
		assert(payload[key] == second[key], "first battle must ignore run seed")
	root.get_node("EventBus").set_pending_combat_init_payload(payload)
	assert(change_scene_to_file(BATTLE) == OK)
	await process_frame
	await process_frame
	await create_timer(0.1).timeout
	var battle = current_scene
	var dialogue = battle.get_node("FirstBattleDialogue")
	assert(_enemies(battle) == 0)
	assert(battle.battle_manager.round_number == 0)
	assert(not battle.battle_ui.visible and not battle.camera.is_processing())
	var player_min_y := INF
	var enemy_max_y := -INF
	for spawn in battle.level_config.player_spawns:
		player_min_y = minf(player_min_y, battle._grid().cell_to_world(spawn.cell).y)
	for spawn in battle.level_config.enemy_spawns:
		enemy_max_y = maxf(enemy_max_y, battle._grid().cell_to_world(spawn.cell).y)
	assert(player_min_y > enemy_max_y, "players below enemies in screen coordinates")
	assert(is_equal_approx(dialogue._portrait_slots.left.root.anchor_top, 0.13))
	await _capture("chapter01-first-battle-before-enemies")
	for i in range(5): dialogue._next()
	assert(_enemies(battle) == 3, "enemy reveal must occur on Lyra's warning")
	await _capture("chapter01-first-battle-enemy-reveal")
	await create_timer(0.6).timeout
	var enemy_focus: Vector2 = battle._grid().to_global(battle._grid().cell_to_world(Vector2i(0, -3)))
	assert(battle.camera.position.distance_to(enemy_focus) < 1.0, "camera must pan to the enemy reveal")
	for i in range(10): dialogue._next()
	await process_frame
	assert(battle.battle_manager.round_number == 1)
	assert(battle.battle_manager.all_units.size() == 7)
	assert(battle.battle_ui.visible and battle.camera.is_processing())
	assert(battle.input_handler.is_processing_unhandled_input())
	assert(run.has_seen_dialogue("story.ch01.first_battle", "profile"))
	await _capture("chapter01-first-battle-playable")
	# Re-run without history, then skip before the spawn cue.
	run._persistent_state["seen_dialogue_ids"] = []
	run._persistent_state["progress_flags"] = {}
	root.get_node("EventBus").set_pending_combat_init_payload(payload)
	assert(change_scene_to_file(BATTLE) == OK)
	await process_frame
	await process_frame
	await create_timer(0.1).timeout
	battle = current_scene
	assert(_enemies(battle) == 0)
	battle.get_node("FirstBattleDialogue").dismiss()
	await process_frame
	assert(_enemies(battle) == 3 and battle.battle_manager.all_units.size() == 7)
	assert(battle.battle_ui.visible and battle.camera.is_processing())
	# Replay the same fixed encounter after a defeat: no repeated conversation.
	root.get_node("EventBus").set_pending_combat_init_payload(payload)
	assert(change_scene_to_file(BATTLE) == OK)
	await process_frame
	await process_frame
	await create_timer(0.1).timeout
	assert(_enemies(current_scene) == 3 and current_scene.battle_manager.round_number == 1)
	assert(not current_scene.has_node("FirstBattleDialogue"))
	run._run_state["current_node_id"] = node.id
	run._resolve_battle_result("player")
	assert(run.has_seen_dialogue("story.ch01.first_battle_cleared", "profile"))
	var later: Dictionary = run._build_battle_payload(node)
	assert(not later.has("story_encounter_id"), "later encounters return to ordinary generation")
	print("[ChapterOneStorySmokeTest] PASS: base, fixed map, timed spawn, full playback, skip, retry, progression")
	quit()
