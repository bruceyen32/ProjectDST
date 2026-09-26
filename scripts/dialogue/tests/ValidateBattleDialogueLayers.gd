extends SceneTree

const Loader = preload("res://scripts/dialogue/BattleDialogueDataLoader.gd")
const Evaluator = preload("res://scripts/dialogue/BattleDialogueConditionEvaluator.gd")
const RelationshipService = preload("res://scripts/dialogue/RelationshipEventService.gd")
const Director = preload("res://scripts/dialogue/BattleDialogueDirector.gd")
const History = preload("res://scripts/dialogue/BattleDialogueHistory.gd")

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var catalog = Loader.new()
	assert(catalog.load_catalog(), "Dialogue layer catalog must load: %s" % [catalog.errors])
	assert(catalog.rules_by_id["pre_battle_standard"].source_layer == "encounter")
	assert(catalog.rules_by_id["relationship_combo_placeholder"].source_layer == "relationship")
	assert(catalog.rules_by_id["quest_battle_placeholder"].source_layer == "quest")
	assert(catalog.lines_by_id["pre_battle_standard"][0].portrait_slot == "left")
	assert(catalog.lines_by_id["pre_battle_standard"][2].portrait_slot == "left")
	assert(catalog.lines_by_id["pre_battle_standard"][2].portrait_action == "replace")
	assert(catalog.lines_by_id["post_battle_defeat"][0].portrait_action == "clear")

	var relationship_store := RelationshipService.apply_event({}, {
		"relationship_event_id": "combo_assist",
		"first_unit_id": "player_mage",
		"second_unit_id": "player_cleric",
		"event_id": "test-combo-1",
	}, 2, 1)
	var pair_key := RelationshipService.canonical_pair("player_mage", "player_cleric")
	assert(pair_key == "player_cleric|player_mage")
	assert(int(relationship_store[pair_key].affinity) == 2)
	var relationship_context := {"relationship_state": relationship_store, "relationship_battle_serial": 1}
	var relationship_result := Evaluator.evaluate(catalog.rules_by_id["relationship_combo_placeholder"], relationship_context, {})
	assert(relationship_result.eligible, "Relationship layer rule should pass after its semantic event: %s" % [relationship_result.failure_reasons])

	var quest_context := {"quest_states": {"dialogue_framework_test": {"state": "active", "stage": "battle", "flags": ["briefed"]}}}
	var quest_result := Evaluator.evaluate(catalog.rules_by_id["quest_battle_placeholder"], quest_context, {})
	assert(quest_result.eligible, "Quest layer rule should pass its state/stage gate: %s" % [quest_result.failure_reasons])
	quest_context.quest_states.dialogue_framework_test.stage = "complete"
	assert(not Evaluator.evaluate(catalog.rules_by_id["quest_battle_placeholder"], quest_context, {}).eligible)

	var event_bus := get_root().get_node("EventBus")
	event_bus.ensure_quest_exists("dialogue_framework_test", "active", "battle")
	var director = Director.new()
	get_root().add_child(director)
	director._catalog = catalog
	director._history = History.new()
	director._history.setup(null)
	director.context = {"party_unit_ids": ["player_warrior", "player_mage", "player_cleric"], "quest_states": {"dialogue_framework_test": {"state": "active", "stage": "battle", "flags": []}}}
	var selected: Dictionary = director._select("pre_battle", "battle_loaded", {})
	assert(String(selected.get("dialogue_id", "")) == "quest_battle_placeholder", "Quest priority must override the encounter opening in the shared arbiter")
	director.queue_free()

	event_bus.ensure_quest_exists("dialogue_framework_flag_test", "active", "battle")
	event_bus.set_quest_flag("dialogue_framework_flag_test", "briefed")
	assert(event_bus.has_quest_flag("dialogue_framework_flag_test", "briefed"), "Quest flags must be available to dialogue conditions")

	GameText.reload()
	assert(GameText.text("battle_dialogue.ui.next", "") != "", "Framework UI placeholders must use localization")
	assert(GameText.text("battle_dialogue.reactive.relationship_combo_placeholder.0", "") != "", "Relationship placeholder must be localized")
	print("ValidateBattleDialogueLayers: PASS")
	quit(0)
