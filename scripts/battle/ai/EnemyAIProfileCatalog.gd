class_name EnemyAIProfileCatalog
extends Resource

const DEFAULT_CATALOG_PATH := "res://resources/ai/ai_profile_catalog.tres"

@export var fallback_profile: EnemyAIProfile = null
@export var profiles: Array[EnemyAIProfile] = []
@export var behavior_rules: Array[EnemyAIBehaviorRule] = []

static func load_for_unit(data) -> EnemyAIProfile:
	var config := _get_unit_config(data)
	if config != null and config.profile != null:
		return config.profile.duplicate(true) as EnemyAIProfile
	var explicit_id := String(data.ai_profile_id).strip_edges().to_lower() if data != null and "ai_profile_id" in data else ""
	if not explicit_id.is_empty():
		return load_profile(explicit_id)
	return load_for_behavior_tag(resolve_behavior_tag(data), _infer_profile_id(data))

static func load_for_behavior_tag(behavior_tag: String, fallback_id: String = "pressure_melee") -> EnemyAIProfile:
	var catalog := _load_catalog()
	var rule := catalog._find_rule(behavior_tag)
	if rule != null and rule.profile != null:
		return rule.profile.duplicate(true) as EnemyAIProfile
	return catalog._duplicate_profile(catalog._find_profile(fallback_id))

static func load_profile(profile_id: String) -> EnemyAIProfile:
	var catalog := _load_catalog()
	var normalized_id := profile_id.strip_edges().to_lower()
	if not catalog._has_profile(normalized_id):
		push_warning("EnemyAIProfileCatalog: missing profile '%s', using fallback" % normalized_id)
	return catalog._duplicate_profile(catalog._find_profile(profile_id))

static func resolve_profile_id(data) -> String:
	var config := _get_unit_config(data)
	if config != null and config.profile != null:
		return config.profile.profile_id.strip_edges().to_lower()
	var explicit_id := String(data.ai_profile_id).strip_edges().to_lower() if data != null and "ai_profile_id" in data else ""
	if not explicit_id.is_empty():
		return explicit_id
	var catalog := _load_catalog()
	var rule := catalog._find_rule(resolve_behavior_tag(data))
	if rule != null and rule.profile != null:
		return rule.profile.profile_id.strip_edges().to_lower()
	return _infer_profile_id(data)

static func resolve_behavior_tag(data) -> String:
	if data == null:
		return ""
	var config := _get_unit_config(data)
	if config != null:
		return config.behavior_tag.strip_edges().to_lower()
	var tag := String(data.ai_behavior_tag).strip_edges().to_lower() if "ai_behavior_tag" in data else ""
	if not tag.is_empty():
		return tag
	var key := String(data.unit_name_key).strip_edges().to_lower() if "unit_name_key" in data else ""
	if "warrior" in key:
		return "warrior"
	if "archer" in key or "slinger" in key:
		return "controller_ranged"
	if "boss" in key or "king" in key:
		return "boss_guardian"
	return ""

static func get_modifiers(data, profile: EnemyAIProfile) -> Array[EnemyBehaviorModifier]:
	var result: Array[EnemyBehaviorModifier] = []
	_append_profile_defaults(result, profile)
	var config := _get_unit_config(data)
	if config != null and config.profile != null:
		for modifier in config.modifiers:
			_upsert_modifier(result, modifier)
		return result
	var catalog := _load_catalog()
	var rule := catalog._find_rule(resolve_behavior_tag(data))
	if rule != null:
		for modifier in rule.default_modifiers:
			_append_modifier(result, modifier)
	if data != null and "ai_modifier_ids" in data:
		for raw_id in data.ai_modifier_ids:
			_append_modifier(result, EnemyBehaviorModifierCatalog.create_modifier(String(raw_id)))
	return result

static func get_modifiers_for_behavior_tag(behavior_tag: String, profile: EnemyAIProfile) -> Array[EnemyBehaviorModifier]:
	var result: Array[EnemyBehaviorModifier] = []
	_append_profile_defaults(result, profile)
	var rule := _load_catalog()._find_rule(behavior_tag)
	if rule != null:
		for modifier in rule.default_modifiers:
			_append_modifier(result, modifier)
	return result

## 舊 API：回傳解析後的 modifier ID；新程式應直接使用 get_modifiers。
static func get_modifier_ids(data, profile: EnemyAIProfile) -> Array[String]:
	return _modifier_ids(get_modifiers(data, profile))

## 舊 API：回傳解析後的 modifier ID；新程式應直接使用 get_modifiers_for_behavior_tag。
static func get_modifier_ids_for_behavior_tag(behavior_tag: String, profile: EnemyAIProfile) -> Array[String]:
	return _modifier_ids(get_modifiers_for_behavior_tag(behavior_tag, profile))

static func _append_profile_defaults(result: Array[EnemyBehaviorModifier], profile: EnemyAIProfile) -> void:
	if profile == null:
		return
	for modifier in profile.default_modifiers:
		_append_modifier(result, modifier)
	for raw_id in profile.default_modifier_ids:
		_append_modifier(result, EnemyBehaviorModifierCatalog.create_modifier(raw_id))

static func _append_modifier(result: Array[EnemyBehaviorModifier], modifier: EnemyBehaviorModifier) -> void:
	if modifier == null:
		return
	var id := modifier.modifier_id.strip_edges().to_lower()
	if not id.is_empty():
		for existing in result:
			if existing != null and existing.modifier_id.strip_edges().to_lower() == id:
				return
	result.append(modifier.duplicate(true) as EnemyBehaviorModifier)

static func _upsert_modifier(result: Array[EnemyBehaviorModifier], modifier: EnemyBehaviorModifier) -> void:
	if modifier == null:
		return
	var id := modifier.modifier_id.strip_edges().to_lower()
	if not id.is_empty():
		for index in range(result.size()):
			var existing := result[index]
			if existing != null and existing.modifier_id.strip_edges().to_lower() == id:
				result[index] = modifier.duplicate(true) as EnemyBehaviorModifier
				return
	result.append(modifier.duplicate(true) as EnemyBehaviorModifier)

static func _modifier_ids(modifiers: Array[EnemyBehaviorModifier]) -> Array[String]:
	var result: Array[String] = []
	for modifier in modifiers:
		if modifier == null:
			continue
		var id := modifier.modifier_id.strip_edges().to_lower()
		if not id.is_empty() and not result.has(id):
			result.append(id)
	return result

static func _get_unit_config(data) -> EnemyAIUnitConfig:
	if data != null and "ai_config" in data and data.ai_config is EnemyAIUnitConfig:
		var config := data.ai_config as EnemyAIUnitConfig
		if config.profile != null:
			return config
	return null

static func _infer_profile_id(data) -> String:
	if data != null and "attack_range" in data and int(data.attack_range) > 1:
		return "skirmish_ranged"
	return "pressure_melee"

static func _load_catalog() -> EnemyAIProfileCatalog:
	var loaded = load(DEFAULT_CATALOG_PATH)
	if loaded is EnemyAIProfileCatalog:
		return loaded as EnemyAIProfileCatalog
	push_warning("EnemyAIProfileCatalog: failed to load %s" % DEFAULT_CATALOG_PATH)
	return EnemyAIProfileCatalog.new()

func _find_profile(raw_id: String) -> EnemyAIProfile:
	var id := raw_id.strip_edges().to_lower()
	if fallback_profile != null and fallback_profile.profile_id.strip_edges().to_lower() == id:
		return fallback_profile
	for profile in profiles:
		if profile != null and profile.profile_id.strip_edges().to_lower() == id:
			return profile
	return fallback_profile

func _has_profile(raw_id: String) -> bool:
	var id := raw_id.strip_edges().to_lower()
	if fallback_profile != null and fallback_profile.profile_id.strip_edges().to_lower() == id:
		return true
	for profile in profiles:
		if profile != null and profile.profile_id.strip_edges().to_lower() == id:
			return true
	return false

func _find_rule(raw_tag: String) -> EnemyAIBehaviorRule:
	var tag := raw_tag.strip_edges().to_lower()
	for rule in behavior_rules:
		if rule != null and rule.behavior_tag.strip_edges().to_lower() == tag:
			return rule
	return null

func _duplicate_profile(source: EnemyAIProfile) -> EnemyAIProfile:
	if source != null:
		return source.duplicate(true) as EnemyAIProfile
	return EnemyAIProfile.new()
