extends SceneTree

const BattleActionServiceScript = preload("res://scripts/battle/ai/BattleActionService.gd")
const EnemyActionGeneratorScript = preload("res://scripts/battle/ai/EnemyActionGenerator.gd")
const EnemyActionScorerScript = preload("res://scripts/battle/ai/EnemyActionScorer.gd")
const EnemyActionPlannerScript = preload("res://scripts/battle/ai/EnemyActionPlanner.gd")
const EnemyAIControllerScript = preload("res://scripts/battle/ai/EnemyAIController.gd")
const UnitDataCsvLoaderScript = preload("res://scripts/units/UnitDataCsvLoader.gd")

const UNIT_DATA_CSV := "res://resources/units/unit_data.csv"
const PROFILE_CATALOG_PATH := "res://resources/ai/ai_profile_catalog.tres"
const CONFIG_CATALOG_PATH := "res://resources/ai/ai_unit_config_catalog.tres"
const DIFFICULTY_CATALOG_PATH := "res://resources/ai/ai_difficulty_catalog.tres"

var _failures: Array[String] = []

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	_check_scripts_parse()
	_check_difficulty_resources()
	_check_modifier_resources()
	_check_profile_catalog()
	_check_unit_config_catalog()
	_check_csv_runtime_integration()
	_check_direct_config_precedence()
	_check_controller_compatibility()
	_check_blackboard()

	if _failures.is_empty():
		print("[EnemyAISmokeTest] PASS")
		quit(0)
	else:
		for failure in _failures:
			push_error("[EnemyAISmokeTest] %s" % failure)
		quit(1)

func _check_scripts_parse() -> void:
	_check(BattleActionServiceScript != null, "BattleActionService parses")
	_check(EnemyActionGeneratorScript != null, "EnemyActionGenerator parses")
	_check(EnemyActionScorerScript != null, "EnemyActionScorer parses")
	_check(EnemyActionPlannerScript != null, "EnemyActionPlanner parses")
	_check(EnemyAIControllerScript != null, "EnemyAIController parses")
	_check_ranged_positioning_rules()

func _check_ranged_positioning_rules() -> void:
	# 現有遠程敵人的普攻距離涵蓋 2 至 6；安全帶內不應因距離評分而後撤。
	for desired_range in [2, 3, 4, 5, 6]:
		for safe_distance in range(2, desired_range + 1):
			for candidate_distance in range(2, desired_range + 1):
				_check(is_zero_approx(EnemyActionScorer.get_positioning_delta(safe_distance, candidate_distance, desired_range, true)), "ranged unit holds safe firing band: %s" % desired_range)
				_check(is_zero_approx(EnemyActionGenerator.get_move_range_priority(safe_distance, candidate_distance, desired_range, true)), "safe firing band remains a valid move candidate: %s" % desired_range)
			_check(EnemyActionScorer.get_positioning_delta(safe_distance, desired_range + 1, desired_range, true) < 0.0, "ranged unit does not leave safe firing band: %s" % desired_range)
			_check(EnemyActionGenerator.get_move_range_priority(safe_distance, desired_range + 1, desired_range, true) < 0.0, "out-of-band move is deprioritized: %s" % desired_range)
		_check(EnemyActionScorer.get_positioning_delta(1, desired_range, desired_range, true) > 0.0, "ranged unit retreats when engaged in melee: %s" % desired_range)
		_check(EnemyActionScorer.get_positioning_delta(desired_range + 2, desired_range, desired_range, true) > 0.0, "ranged unit closes when outside firing range: %s" % desired_range)

func _check_difficulty_resources() -> void:
	var catalog = load(DIFFICULTY_CATALOG_PATH)
	_check(catalog is AIDifficultyCatalogData, "difficulty catalog loads")
	var expected := {
		"story": ["story", 1, 1, 5, AIDifficultyPolicy.CoordinationMode.NONE],
		"normal": ["normal", 2, 4, 10, AIDifficultyPolicy.CoordinationMode.OCCUPANCY_ONLY],
		"hard": ["hard", 2, 6, 16, AIDifficultyPolicy.CoordinationMode.FOCUS_AND_RESERVATION],
		"challenge": ["challenge", 3, 8, 24, AIDifficultyPolicy.CoordinationMode.COMBO_PLANNING],
		"easy": ["story", 1, 1, 5, AIDifficultyPolicy.CoordinationMode.NONE],
		"elite": ["hard", 2, 6, 16, AIDifficultyPolicy.CoordinationMode.FOCUS_AND_RESERVATION],
		"boss": ["challenge", 3, 8, 24, AIDifficultyPolicy.CoordinationMode.COMBO_PLANNING],
		"nightmare": ["challenge", 3, 8, 24, AIDifficultyPolicy.CoordinationMode.COMBO_PLANNING],
		"unknown": ["normal", 2, 4, 10, AIDifficultyPolicy.CoordinationMode.OCCUPANCY_ONLY],
	}
	for requested_id in expected:
		var policy := EnemyAIDifficultyCatalog.create_policy(requested_id)
		var row: Array = expected[requested_id]
		_check(policy.policy_id == row[0], "difficulty alias resolves: %s" % requested_id)
		_check(policy.planning_depth == row[1], "planning depth: %s" % requested_id)
		_check(policy.max_actions_per_turn == row[2], "action limit: %s" % requested_id)
		_check(policy.candidate_limit == row[3], "candidate limit: %s" % requested_id)
		_check(policy.coordination_mode == row[4], "coordination mode: %s" % requested_id)
	var first := EnemyAIDifficultyCatalog.create_policy("normal")
	var second := EnemyAIDifficultyCatalog.create_policy("normal")
	first.debug_decisions = true
	_check(first != second and not second.debug_decisions, "difficulty policies are isolated instances")

func _check_modifier_resources() -> void:
	var expected := {
		"prefer_cliff_execution": ["hazard_push", 4.0],
		"retreat_from_melee": ["retreat_value", 1.5],
		"focus_high_mobility": ["target_mobility", 0.35],
		"protect_ally": ["protection_value", 1.5],
		"reserve_ap_for_skill": ["ap_preservation", 0.8],
		"prefer_surface_combo": ["surface_combo", 2.0],
	}
	for modifier_id in expected:
		var modifier := EnemyBehaviorModifierCatalog.create_modifier(modifier_id)
		var row: Array = expected[modifier_id]
		_check(modifier is MetricWeightModifier, "modifier resource loads: %s" % modifier_id)
		if modifier is MetricWeightModifier:
			_check(modifier.metric_key == row[0], "modifier metric: %s" % modifier_id)
			_check(is_equal_approx(modifier.metric_weight, row[1]), "modifier weight: %s" % modifier_id)
	var first := EnemyBehaviorModifierCatalog.create_modifier("retreat_from_melee")
	var second := EnemyBehaviorModifierCatalog.create_modifier("retreat_from_melee")
	if first is MetricWeightModifier and second is MetricWeightModifier:
		first.metric_weight = 99.0
		_check(first != second and not is_equal_approx(second.metric_weight, 99.0), "modifier instances are isolated")

func _check_profile_catalog() -> void:
	var catalog = load(PROFILE_CATALOG_PATH)
	_check(catalog is EnemyAIProfileCatalog, "profile catalog loads")
	if catalog is EnemyAIProfileCatalog:
		_check_unique_ids(catalog.profiles.map(func(profile): return profile.profile_id), "profile")
		_check_unique_ids(catalog.behavior_rules.map(func(rule): return rule.behavior_tag), "behavior tag")
		for rule in catalog.behavior_rules:
			_check(rule != null and rule.profile != null, "behavior rule has a profile")
	var expected_tags := {
		"warrior": "pressure_melee", "raider": "pressure_melee", "berserker": "pressure_melee",
		"anti_mobility": "skirmish_ranged", "controller_ranged": "skirmish_ranged",
		"disruptor": "zone_controller", "trap_thrower": "zone_controller",
		"summoner": "support_summon", "resource_lock": "support_summon",
		"defender": "guardian", "boss_guardian": "boss_guardian",
		"resonance_core": "reaction_counter",
	}
	for behavior_tag in expected_tags:
		var data := UnitData.new()
		data.ai_behavior_tag = behavior_tag
		_check(EnemyAIProfileCatalog.resolve_profile_id(data) == expected_tags[behavior_tag], "tag maps to profile: %s" % behavior_tag)
	var first := EnemyAIProfileCatalog.load_profile("pressure_melee")
	var second := EnemyAIProfileCatalog.load_profile("pressure_melee")
	first.utility_weights["damage"] = 99.0
	_check(first != second and not is_equal_approx(float(second.utility_weights["damage"]), 99.0), "profiles are isolated instances")
	var boss_profile := EnemyAIProfileCatalog.load_profile("boss_guardian")
	_check(boss_profile is BossAIProfile, "boss profile resolves through catalog")
	if boss_profile is BossAIProfile:
		_check(boss_profile.phases.size() == 3, "boss phases load")
		_check(boss_profile.is_protection_target, "boss protection role is data-driven")

func _check_unit_config_catalog() -> void:
	var catalog = load(CONFIG_CATALOG_PATH)
	_check(catalog is EnemyAIUnitConfigCatalog, "unit config catalog loads")
	if catalog is EnemyAIUnitConfigCatalog:
		_check_unique_ids(catalog.configs.map(func(config): return config.config_id), "unit config")
		for config in catalog.configs:
			_check(config != null and config.profile != null, "unit config has a profile")
		for alias_id in catalog.aliases:
			_check(EnemyAIUnitConfigCatalog.load_config(alias_id) != null, "unit alias target exists: %s" % alias_id)
	var first := EnemyAIUnitConfigCatalog.load_config("enemy_archer_scout")
	var second := EnemyAIUnitConfigCatalog.load_config("enemy_archer_scout")
	_check(first != null and first.config_id == "anti_mobility", "unit alias resolves to shared config")
	_check(first != second, "unit configs are isolated instances")

func _check_csv_runtime_integration() -> void:
	var units: Dictionary = UnitDataCsvLoaderScript.load_units(UNIT_DATA_CSV)
	var expected_profiles := {
		"enemy_archer_fast": "skirmish_ranged", "enemy_warrior": "pressure_melee",
		"enemy_archer_scout": "skirmish_ranged", "enemy_goblin_raider": "pressure_melee",
		"enemy_goblin_shieldbearer": "guardian", "enemy_goblin_berserker": "pressure_melee",
		"enemy_goblin_slinger": "skirmish_ranged", "enemy_goblin_bomber": "zone_controller",
		"enemy_goblin_beast_tamer": "support_summon", "boss_goblin_shaman": "support_summon",
		"boss_goblin_king": "boss_guardian", "enemy_trap_thrower": "zone_controller",
		"enemy_resonance_core": "reaction_counter",
	}
	for unit_id in expected_profiles:
		_check(units.has(unit_id), "CSV enemy exists: %s" % unit_id)
		if not units.has(unit_id):
			continue
		var data: UnitData = units[unit_id]
		_check(data.unit_id == unit_id, "stable unit ID assigned: %s" % unit_id)
		_check(data.ai_config != null, "AI config attached during CSV load: %s" % unit_id)
		_check(EnemyAIProfileCatalog.resolve_profile_id(data) == expected_profiles[unit_id], "runtime profile preserved: %s" % unit_id)
	var scout: UnitData = units["enemy_archer_scout"]
	_check(_modifier_ids(EnemyAIProfileCatalog.get_modifiers(scout, EnemyAIProfileCatalog.load_for_unit(scout))) == ["retreat_from_melee", "focus_high_mobility"], "scout modifiers merge and dedupe")
	var trap: UnitData = units["enemy_trap_thrower"]
	_check(_modifier_ids(EnemyAIProfileCatalog.get_modifiers(trap, EnemyAIProfileCatalog.load_for_unit(trap))) == ["prefer_surface_combo", "prefer_cliff_execution", "retreat_from_melee"], "trap modifiers preserve behavior")

func _check_direct_config_precedence() -> void:
	var data := UnitData.new()
	data.ai_profile_id = "pressure_melee"
	data.ai_behavior_tag = "warrior"
	data.ai_modifier_ids = ["prefer_cliff_execution"]
	data.ai_config = EnemyAIUnitConfigCatalog.load_config("anti_mobility")
	_check(EnemyAIProfileCatalog.resolve_profile_id(data) == "skirmish_ranged", "direct config overrides legacy profile")
	var ids := _modifier_ids(EnemyAIProfileCatalog.get_modifiers(data, EnemyAIProfileCatalog.load_for_unit(data)))
	_check(ids == ["retreat_from_melee", "focus_high_mobility"], "direct config is authoritative over legacy modifiers")

func _check_controller_compatibility() -> void:
	var data := UnitData.new()
	data.ai_config = EnemyAIUnitConfigCatalog.load_config("anti_mobility")
	var controller = EnemyAIControllerScript.new()
	controller.configure_for_unit(data)
	_check(controller.profile.profile_id == "skirmish_ranged", "controller accepts direct config")
	_check(_modifier_ids(controller.modifiers) == ["retreat_from_melee", "focus_high_mobility"], "controller receives resource modifiers")
	controller.free()
	var legacy_controller = EnemyAIControllerScript.new()
	legacy_controller.configure_behavior_tag("trap_thrower")
	legacy_controller.configure_for_unit(UnitData.new())
	_check(legacy_controller.profile.profile_id == "zone_controller", "legacy behavior-tag API remains compatible")
	legacy_controller.free()

func _check_blackboard() -> void:
	var blackboard := EnemyTeamBlackboard.new()
	blackboard.begin_round(1)
	_check(blackboard.reserve_cell(Vector2i(1, 2), 100), "blackboard reserves cell")
	_check(blackboard.is_cell_reserved_by_other(Vector2i(1, 2), 200), "blackboard detects reservation conflict")

func _modifier_ids(modifiers: Array[EnemyBehaviorModifier]) -> Array[String]:
	var result: Array[String] = []
	for modifier in modifiers:
		if modifier != null:
			result.append(modifier.modifier_id)
	return result

func _check_unique_ids(raw_ids: Array, label: String) -> void:
	var seen: Dictionary = {}
	for raw_id in raw_ids:
		var id := String(raw_id).strip_edges().to_lower()
		_check(not id.is_empty(), "%s ID is not empty" % label)
		_check(not seen.has(id), "%s ID is unique: %s" % [label, id])
		seen[id] = true

func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures.append(label)
