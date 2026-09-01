class_name EnemyTraitSystem
extends RefCounted

const GameText = preload("res://scripts/localization/GameText.gd")

const RELATION_NORMAL := "normal"
const RELATION_RESIST := "resist"
const RELATION_WEAK := "weak"
const RELATION_IMMUNE := "immune"


static func get_profile(unit) -> EnemyTraitProfile:
	if unit == null or not is_instance_valid(unit) or unit.data == null:
		return null
	if not "enemy_trait_profile" in unit.data:
		return null
	return unit.data.enemy_trait_profile as EnemyTraitProfile


static func get_damage_tags(skill = null, extra_tags: Array = []) -> Array[String]:
	var tags: Array[String] = []
	if skill != null:
		if "effect_tags" in skill:
			for raw_tag in skill.effect_tags:
				_append_tag(tags, String(raw_tag))
		if "damage_type" in skill:
			_append_tag(tags, _damage_type_tag(int(skill.damage_type)))
	for raw_tag in extra_tags:
		_append_tag(tags, String(raw_tag))
	if tags.is_empty() and skill == null:
		# Basic attacks and legacy direct combat hits are physical by default.
		tags.append("physical")
	return tags


static func evaluate_incoming_damage(target, raw_damage: int, skill = null, extra_tags: Array = []) -> Dictionary:
	return evaluate_damage(get_profile(target), raw_damage, get_damage_tags(skill, extra_tags))


static func evaluate_damage(profile: EnemyTraitProfile, raw_damage: int, raw_tags: Array) -> Dictionary:
	var damage := maxi(0, raw_damage)
	var tags := _normalized_tags(raw_tags)
	var result := {
		"damage": damage,
		"multiplier": 1.0,
		"relation": RELATION_NORMAL,
		"matched_tag": "",
		"tags": tags,
	}
	if profile == null or damage <= 0:
		return result

	var matched := _first_match(tags, profile.immune_damage_tags)
	if not matched.is_empty():
		result["damage"] = 0
		result["multiplier"] = 0.0
		result["relation"] = RELATION_IMMUNE
		result["matched_tag"] = matched
		return result

	matched = _first_match(tags, profile.weakness_damage_tags)
	if not matched.is_empty():
		result["damage"] = maxi(0, int(ceil(float(damage) * profile.weakness_multiplier)))
		result["multiplier"] = profile.weakness_multiplier
		result["relation"] = RELATION_WEAK
		result["matched_tag"] = matched
		return result

	matched = _first_match(tags, profile.resistance_damage_tags)
	if not matched.is_empty():
		result["damage"] = maxi(0, int(ceil(float(damage) * profile.resistance_multiplier)))
		result["multiplier"] = profile.resistance_multiplier
		result["relation"] = RELATION_RESIST
		result["matched_tag"] = matched
	return result


static func evaluate_surface_damage(unit, raw_damage: int, surface_id: String) -> Dictionary:
	var profile := get_profile(unit)
	var id := _normalize_tag(surface_id)
	var wet_suppressed: bool = profile != null and profile.wet_suppresses_surface_affinity \
		and unit.has_method("has_wet_status") and unit.has_wet_status()
	if profile != null and not wet_suppressed and _packed_has(profile.immune_surface_damage_ids, id):
		return {
			"damage": 0,
			"multiplier": 0.0,
			"relation": RELATION_IMMUNE,
			"matched_tag": id,
			"tags": get_surface_damage_tags(id),
		}
	return evaluate_damage(profile, raw_damage, get_surface_damage_tags(id))


static func get_surface_damage_tags(surface_id: String) -> Array[String]:
	match _normalize_tag(surface_id):
		"fire":
			return ["fire", "surface"]
		"electrified_water":
			return ["lightning", "water", "surface"]
		"holy":
			return ["holy", "surface"]
		"explosion":
			return ["fire", "physical", "surface"]
		_:
			return [_normalize_tag(surface_id), "surface"]


static func wet_suppresses_affinity(unit) -> bool:
	var profile := get_profile(unit)
	return profile != null and profile.wet_suppresses_surface_affinity


static func show_relation(unit, relation: String) -> void:
	if unit == null or not is_instance_valid(unit) or not unit.has_method("show_status_text"):
		return
	match relation:
		RELATION_IMMUNE:
			unit.show_status_text(GameText.text("battle.relation.immune", "Immune"), Color(0.72, 0.78, 0.84, 1.0))
		RELATION_WEAK:
			unit.show_status_text(GameText.text("battle.relation.weak", "Weak"), Color(1.0, 0.72, 0.28, 1.0))
		RELATION_RESIST:
			unit.show_status_text(GameText.text("battle.relation.resist", "Resist"), Color(0.5, 0.78, 1.0, 1.0))


static func _damage_type_tag(damage_type: int) -> String:
	match damage_type:
		SkillData.DamageType.FIRE:
			return "fire"
		SkillData.DamageType.ICE:
			return "ice"
		SkillData.DamageType.LIGHTNING:
			return "lightning"
		SkillData.DamageType.HEAL:
			return "heal"
		_:
			return "physical"


static func _normalized_tags(raw_tags: Array) -> Array[String]:
	var tags: Array[String] = []
	for raw_tag in raw_tags:
		_append_tag(tags, String(raw_tag))
	return tags


static func _append_tag(tags: Array[String], raw_tag: String) -> void:
	var tag := _normalize_tag(raw_tag)
	if not tag.is_empty() and not tags.has(tag):
		tags.append(tag)


static func _normalize_tag(raw_tag: String) -> String:
	return raw_tag.strip_edges().to_lower().trim_prefix("[").trim_suffix("]")


static func _first_match(tags: Array[String], candidates: PackedStringArray) -> String:
	for raw_candidate in candidates:
		var candidate := _normalize_tag(String(raw_candidate))
		if tags.has(candidate):
			return candidate
	return ""


static func _packed_has(candidates: PackedStringArray, value: String) -> bool:
	return not _first_match([value], candidates).is_empty()
