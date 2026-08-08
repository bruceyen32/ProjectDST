class_name EnemyAIDifficultyCatalog
extends RefCounted

static func create_policy(raw_id: String) -> AIDifficultyPolicy:
	var id := raw_id.strip_edges().to_lower()
	var policy := AIDifficultyPolicy.new()
	match id:
		"story", "easy":
			policy.policy_id = "story"
			policy.planning_depth = 1
			policy.max_actions_per_turn = 1
			policy.candidate_limit = 5
			policy.allow_skill_optimization = false
			policy.coordination_mode = AIDifficultyPolicy.CoordinationMode.NONE
		"elite", "hard":
			policy.policy_id = "hard"
			policy.planning_depth = 2
			policy.max_actions_per_turn = 6
			policy.candidate_limit = 16
			policy.coordination_mode = AIDifficultyPolicy.CoordinationMode.FOCUS_AND_RESERVATION
			policy.use_expected_surface_risk = true
		"boss", "challenge", "nightmare":
			policy.policy_id = "challenge"
			policy.planning_depth = 3
			policy.max_actions_per_turn = 8
			policy.candidate_limit = 24
			policy.coordination_mode = AIDifficultyPolicy.CoordinationMode.COMBO_PLANNING
			policy.use_expected_surface_risk = true
		_:
			policy.policy_id = "normal"
			policy.planning_depth = 2
			policy.max_actions_per_turn = 4
			policy.candidate_limit = 10
			policy.coordination_mode = AIDifficultyPolicy.CoordinationMode.OCCUPANCY_ONLY
	return policy
