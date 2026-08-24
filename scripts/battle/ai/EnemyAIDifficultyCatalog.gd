class_name EnemyAIDifficultyCatalog
extends RefCounted

const DEFAULT_CATALOG_PATH := "res://resources/ai/ai_difficulty_catalog.tres"

static func create_policy(raw_id: String) -> AIDifficultyPolicy:
	var loaded = load(DEFAULT_CATALOG_PATH)
	if loaded is AIDifficultyCatalogData:
		return (loaded as AIDifficultyCatalogData).create_policy(raw_id)
	push_warning("EnemyAIDifficultyCatalog: failed to load %s" % DEFAULT_CATALOG_PATH)
	var fallback := AIDifficultyPolicy.new()
	fallback.policy_id = "normal"
	return fallback
