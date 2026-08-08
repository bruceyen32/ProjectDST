class_name AIDifficultyPolicy
extends Resource

enum CoordinationMode {
	NONE,
	OCCUPANCY_ONLY,
	FOCUS_AND_RESERVATION,
	COMBO_PLANNING,
}

@export var policy_id: String = "normal"
@export var planning_depth: int = 1
@export var max_actions_per_turn: int = 4
@export var candidate_limit: int = 8
@export var allow_skill_optimization: bool = true
@export var coordination_mode: CoordinationMode = CoordinationMode.OCCUPANCY_ONLY
@export var use_expected_surface_risk: bool = false
@export var debug_decisions: bool = false
