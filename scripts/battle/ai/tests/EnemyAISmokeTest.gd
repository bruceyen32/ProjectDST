extends SceneTree

const BattleActionServiceScript = preload("res://scripts/battle/ai/BattleActionService.gd")
const EnemyActionGeneratorScript = preload("res://scripts/battle/ai/EnemyActionGenerator.gd")
const EnemyActionScorerScript = preload("res://scripts/battle/ai/EnemyActionScorer.gd")
const EnemyActionPlannerScript = preload("res://scripts/battle/ai/EnemyActionPlanner.gd")
const EnemyAIControllerScript = preload("res://scripts/battle/ai/EnemyAIController.gd")

var _failures: Array[String] = []

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	_check(BattleActionServiceScript != null, "BattleActionService parses")
	_check(EnemyActionGeneratorScript != null, "EnemyActionGenerator parses")
	_check(EnemyActionScorerScript != null, "EnemyActionScorer parses")
	_check(EnemyActionPlannerScript != null, "EnemyActionPlanner parses")
	_check(EnemyAIControllerScript != null, "EnemyAIController parses")

	var normal := EnemyAIDifficultyCatalog.create_policy("normal")
	var elite := EnemyAIDifficultyCatalog.create_policy("elite")
	var boss := EnemyAIDifficultyCatalog.create_policy("boss")
	_check(normal.policy_id == "normal", "normal policy resolves")
	_check(elite.coordination_mode == AIDifficultyPolicy.CoordinationMode.FOCUS_AND_RESERVATION, "elite enables focus")
	_check(boss.planning_depth == 3, "boss enables deeper planning")

	for profile_id in ["pressure_melee", "skirmish_ranged", "zone_controller", "support_summon", "guardian", "reaction_counter"]:
		var profile = load("res://resources/ai/profiles/%s.tres" % profile_id)
		_check(profile is EnemyAIProfile, "profile loads: %s" % profile_id)
	var boss_profile = load("res://resources/ai/profiles/boss_guardian.tres")
	_check(boss_profile is BossAIProfile, "boss profile loads")
	if boss_profile is BossAIProfile:
		_check((boss_profile as BossAIProfile).phases.size() == 3, "boss phases load")

	var modifiers := EnemyBehaviorModifierCatalog.create_many(["prefer_cliff_execution", "retreat_from_melee"])
	_check(modifiers.size() == 2, "behavior modifiers resolve")
	var blackboard := EnemyTeamBlackboard.new()
	blackboard.begin_round(1)
	_check(blackboard.reserve_cell(Vector2i(1, 2), 100), "blackboard reserves cell")
	_check(blackboard.is_cell_reserved_by_other(Vector2i(1, 2), 200), "blackboard detects reservation conflict")

	if _failures.is_empty():
		print("[EnemyAISmokeTest] PASS")
		quit(0)
	else:
		for failure in _failures:
			push_error("[EnemyAISmokeTest] %s" % failure)
		quit(1)

func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures.append(label)
