class_name EnemyBehaviorModifierCatalog
extends RefCounted

const MODIFIER_DIR := "res://resources/ai/modifiers"

static func create_many(ids: Array[String]) -> Array[EnemyBehaviorModifier]:
	var result: Array[EnemyBehaviorModifier] = []
	for id in ids:
		var modifier := create_modifier(id)
		if modifier != null:
			result.append(modifier)
	return result

static func create_modifier(raw_id: String) -> EnemyBehaviorModifier:
	var id := raw_id.strip_edges().to_lower()
	if id.is_empty():
		return null
	if "/" in id or String.chr(92) in id or ".." in id:
		push_warning("EnemyBehaviorModifierCatalog: invalid modifier ID '%s'" % id)
		return null
	var resource_path := "%s/%s.tres" % [MODIFIER_DIR, id]
	var loaded = load(resource_path)
	if loaded is EnemyBehaviorModifier:
		return (loaded as EnemyBehaviorModifier).duplicate(true) as EnemyBehaviorModifier
	push_warning("EnemyBehaviorModifierCatalog: missing modifier '%s'" % id)
	return null
