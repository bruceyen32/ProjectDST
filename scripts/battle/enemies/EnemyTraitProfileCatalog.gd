class_name EnemyTraitProfileCatalog
extends Resource

const DEFAULT_CATALOG_PATH := "res://resources/enemies/enemy_trait_profile_catalog.tres"

@export var profiles: Array[EnemyTraitProfile] = []
@export var aliases: Dictionary = {}


static func load_profile(raw_id: String) -> EnemyTraitProfile:
	var id := raw_id.strip_edges().to_lower()
	if id.is_empty():
		return null
	var loaded = load(DEFAULT_CATALOG_PATH)
	if not loaded is EnemyTraitProfileCatalog:
		push_warning("EnemyTraitProfileCatalog: failed to load %s" % DEFAULT_CATALOG_PATH)
		return null
	var catalog := loaded as EnemyTraitProfileCatalog
	id = String(catalog.aliases.get(id, id)).strip_edges().to_lower()
	for profile in catalog.profiles:
		if profile != null and profile.normalized_trait_id() == id:
			return profile.duplicate(true) as EnemyTraitProfile
	return null

