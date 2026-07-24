class_name RogueliteBattleDifficultyRule
extends Resource

@export var difficulty_id: String = "normal"
@export var node_type: String = "*"
@export var min_floor: int = 0
@export var max_floor: int = 99

@export var map_width: int = 13
@export var map_height: int = 13
@export var max_elevation: int = 2
@export var hill_density: float = 1.0
@export var hill_dispersion: float = 0.5

@export var allow_obstacles: bool = true
@export var obstacle_density: float = 0.10
@export var ramp_density: float = 0.55
@export var surface_coverage: float = 0.18
@export var cluster_strength: float = 0.45
@export var attack_direction: int = 0
@export var allowed_surfaces: Array[String] = ["water", "mud"]
