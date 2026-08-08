class_name EnemyAISharedState
extends Node

var blackboard := EnemyTeamBlackboard.new()
var difficulty_policy := AIDifficultyPolicy.new()

func configure(policy_id: String, debug_decisions: bool = false) -> void:
	difficulty_policy = EnemyAIDifficultyCatalog.create_policy(policy_id)
	difficulty_policy.debug_decisions = debug_decisions
