class_name AIDifficultyPolicy
extends Resource

enum CoordinationMode {
	NONE,
	OCCUPANCY_ONLY,
	FOCUS_AND_RESERVATION,
	COMBO_PLANNING,
}

@export_group("Identity")
@export var policy_id: String = "normal"
@export var display_name: String = "Normal"
@export_multiline var description: String = ""

@export_group("Planning")
@export_range(1, 3, 1) var planning_depth: int = 1
@export_range(1, 16, 1) var max_actions_per_turn: int = 4
@export_range(1, 64, 1) var candidate_limit: int = 8
@export var allow_skill_optimization: bool = true

@export_group("Coordination")
@export var coordination_mode: CoordinationMode = CoordinationMode.OCCUPANCY_ONLY
@export var use_expected_surface_risk: bool = false

@export_group("Debug")
@export var debug_decisions: bool = false
