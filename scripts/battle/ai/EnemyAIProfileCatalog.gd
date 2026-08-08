class_name EnemyAIProfileCatalog
extends RefCounted

const PROFILE_DIR := "res://resources/ai/profiles"

const TAG_TO_PROFILE := {
	"warrior": "pressure_melee",
	"raider": "pressure_melee",
	"berserker": "pressure_melee",
	"anti_mobility": "skirmish_ranged",
	"controller_ranged": "skirmish_ranged",
	"disruptor": "zone_controller",
	"trap_thrower": "zone_controller",
	"summoner": "support_summon",
	"resource_lock": "support_summon",
	"defender": "guardian",
	"boss_guardian": "boss_guardian",
	"resonance_core": "reaction_counter",
}

const TAG_MODIFIERS := {
	"anti_mobility": ["retreat_from_melee", "focus_high_mobility"],
	"controller_ranged": ["retreat_from_melee"],
	"trap_thrower": ["prefer_cliff_execution", "retreat_from_melee"],
	"resource_lock": ["reserve_ap_for_skill", "protect_ally"],
	"defender": ["protect_ally"],
	"boss_guardian": ["protect_ally", "reserve_ap_for_skill"],
	"resonance_core": ["prefer_surface_combo"],
}

static func load_for_unit(data) -> EnemyAIProfile:
	return load_profile(resolve_profile_id(data))

static func load_for_behavior_tag(behavior_tag: String) -> EnemyAIProfile:
	return load_profile(String(TAG_TO_PROFILE.get(behavior_tag.strip_edges().to_lower(), "pressure_melee")))

static func load_profile(profile_id: String) -> EnemyAIProfile:
	var resource_path := "%s/%s.tres" % [PROFILE_DIR, profile_id]
	var loaded = load(resource_path)
	if loaded is EnemyAIProfile:
		return (loaded as EnemyAIProfile).duplicate(true) as EnemyAIProfile
	push_warning("EnemyAIProfileCatalog: missing profile '%s', using pressure_melee" % profile_id)
	var fallback = load("%s/pressure_melee.tres" % PROFILE_DIR)
	return ((fallback as EnemyAIProfile).duplicate(true) as EnemyAIProfile) if fallback is EnemyAIProfile else EnemyAIProfile.new()

static func resolve_profile_id(data) -> String:
	if data == null:
		return "pressure_melee"
	var explicit_id := String(data.ai_profile_id).strip_edges().to_lower() if "ai_profile_id" in data else ""
	if not explicit_id.is_empty():
		return explicit_id
	var tag := resolve_behavior_tag(data)
	return String(TAG_TO_PROFILE.get(tag, _infer_profile_id(data)))

static func resolve_behavior_tag(data) -> String:
	if data == null:
		return ""
	var tag := String(data.ai_behavior_tag).strip_edges().to_lower()
	if not tag.is_empty():
		return tag
	var key := String(data.unit_name_key).strip_edges().to_lower()
	if "warrior" in key:
		return "warrior"
	if "archer" in key or "slinger" in key:
		return "controller_ranged"
	if "boss" in key or "king" in key:
		return "boss_guardian"
	return ""

static func get_modifier_ids(data, profile: EnemyAIProfile) -> Array[String]:
	var result: Array[String] = []
	if profile != null:
		for id in profile.default_modifier_ids:
			_append_unique(result, id)
	var tag := resolve_behavior_tag(data)
	var tag_ids: Variant = TAG_MODIFIERS.get(tag, [])
	if typeof(tag_ids) == TYPE_ARRAY:
		for id in tag_ids:
			_append_unique(result, String(id))
	if data != null and "ai_modifier_ids" in data:
		for id in data.ai_modifier_ids:
			_append_unique(result, String(id))
	return result

static func get_modifier_ids_for_behavior_tag(behavior_tag: String, profile: EnemyAIProfile) -> Array[String]:
	var result: Array[String] = []
	if profile != null:
		for id in profile.default_modifier_ids:
			_append_unique(result, id)
	var tag_ids: Variant = TAG_MODIFIERS.get(behavior_tag.strip_edges().to_lower(), [])
	if typeof(tag_ids) == TYPE_ARRAY:
		for id in tag_ids:
			_append_unique(result, String(id))
	return result

static func _infer_profile_id(data) -> String:
	if data != null and int(data.attack_range) > 1:
		return "skirmish_ranged"
	return "pressure_melee"

static func _append_unique(values: Array[String], raw_value: String) -> void:
	var value := raw_value.strip_edges().to_lower()
	if not value.is_empty() and not values.has(value):
		values.append(value)
