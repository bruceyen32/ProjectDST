class_name EnemyAIUnitConfigCatalog
extends Resource

const DEFAULT_CATALOG_PATH := "res://resources/ai/ai_unit_config_catalog.tres"

@export var configs: Array[EnemyAIUnitConfig] = []
@export var aliases: Dictionary = {}

static func load_config(raw_id: String) -> EnemyAIUnitConfig:
	var id := raw_id.strip_edges().to_lower()
	if id.is_empty():
		return null
	var loaded = load(DEFAULT_CATALOG_PATH)
	if not loaded is EnemyAIUnitConfigCatalog:
		push_warning("EnemyAIUnitConfigCatalog: failed to load %s" % DEFAULT_CATALOG_PATH)
		return null
	var catalog := loaded as EnemyAIUnitConfigCatalog
	id = String(catalog.aliases.get(id, id)).strip_edges().to_lower()
	for config in catalog.configs:
		if config != null and config.config_id.strip_edges().to_lower() == id:
			return config.duplicate(true) as EnemyAIUnitConfig
	push_warning("EnemyAIUnitConfigCatalog: missing config '%s'" % id)
	return null
