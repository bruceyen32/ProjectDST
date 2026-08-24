class_name AIDifficultyCatalogData
extends Resource

@export var default_policy: AIDifficultyPolicy = null
@export var policies: Array[AIDifficultyPolicy] = []
@export var aliases: Dictionary = {}

func create_policy(raw_id: String) -> AIDifficultyPolicy:
	var requested_id := raw_id.strip_edges().to_lower()
	requested_id = String(aliases.get(requested_id, requested_id)).strip_edges().to_lower()
	for policy in policies:
		if policy != null and policy.policy_id.strip_edges().to_lower() == requested_id:
			return policy.duplicate(true) as AIDifficultyPolicy
	if default_policy != null:
		return default_policy.duplicate(true) as AIDifficultyPolicy
	return AIDifficultyPolicy.new()
