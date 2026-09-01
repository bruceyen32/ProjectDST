class_name EnemyTraitProfile
extends Resource

## Data-only combat identity shared by enemies with the same material or ecology.
## AI behavior remains in EnemyAIProfile; this resource only describes how the
## unit receives damage and interacts with battlefield surfaces.

@export_group("Identity")
@export var trait_id: String = ""
@export var creature_type: String = ""
@export var environment_profile: String = "none"

@export_group("Damage Relations")
@export var immune_damage_tags: PackedStringArray = PackedStringArray()
@export var resistance_damage_tags: PackedStringArray = PackedStringArray()
@export var weakness_damage_tags: PackedStringArray = PackedStringArray()
@export_range(0.0, 1.0, 0.05) var resistance_multiplier: float = 0.6
@export_range(1.0, 3.0, 0.05) var weakness_multiplier: float = 1.35

@export_group("Surface Affinity")
@export var immune_surface_damage_ids: PackedStringArray = PackedStringArray()
## Wet/Doused temporarily disables native surface-damage immunity. This is
## enabled for fire elementals, but remains opt-in for other trait profiles.
@export var wet_suppresses_surface_affinity: bool = false


func normalized_trait_id() -> String:
	return trait_id.strip_edges().to_lower()

