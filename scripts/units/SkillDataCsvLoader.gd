## SkillDataCsvLoader.gd — 從 CSV 載入技能數值，並覆蓋到基礎 SkillData 資源
extends RefCounted

const SKILL_PATHS := {
	"warrior_00_slash": "res://resources/units/skills/skill_slash.tres",
	"warrior_00_push": "res://resources/units/skills/skill_push.tres",
	"mage_00_fireball": "res://resources/units/skills/skill_fireball.tres",
	"mage_00_rainstorm": "res://resources/units/skills/skill_rainstorm.tres",
	"mage_00_thunder_lance": "res://resources/units/skills/skill_thunder_lance.tres",
	"mage_00_teleport": "res://resources/units/skills/skill_teleport.tres",
	"rogue_00_shadow_stab": "res://resources/units/skills/skill_shadow_stab.tres",
	"rogue_00_hook_pull": "res://resources/units/skills/skill_hook_pull.tres",
	"cleric_00_holy_mend": "res://resources/units/skills/skill_holy_mend.tres",
	"cleric_00_sanctify_rain": "res://resources/units/skills/skill_sanctify_rain.tres",
}

const SKILL_DATA_CSV := "res://resources/units/skills/skill_data.csv"

static var _skill_rows: Dictionary = {}

static func load_skill(skill_id: String) -> SkillData:
	var key := skill_id.strip_edges().to_lower()
	if key == "":
		return null

	_ensure_skill_rows_loaded()

	var skill := _load_base_skill_resource(key)
	if skill == null:
		return null
	if _skill_rows.has(key):
		_apply_row(skill, _skill_rows[key])
	else:
		push_warning("Skill CSV row not found, using .tres defaults: %s" % key)
	return skill

static func _load_base_skill_resource(skill_key: String) -> SkillData:
	var resource_path := ""
	if SKILL_PATHS.has(skill_key):
		resource_path = SKILL_PATHS[skill_key]
	else:
		resource_path = "res://resources/units/skills/skill_%s.tres" % skill_key

	if ResourceLoader.exists(resource_path):
		var base_skill = load(resource_path)
		if base_skill == null:
			push_error("Failed to load skill resource: %s" % resource_path)
			return null
		return (base_skill as SkillData).duplicate(true)

	# CSV-first fallback: allows introducing new skill IDs before creating dedicated .tres assets.
	var skill := SkillData.new()
	skill.skill_name_key = "skill.%s.name" % skill_key
	skill.description_key = "skill.%s.desc" % skill_key
	skill.skill_name = skill_key.capitalize()
	return skill

static func _ensure_skill_rows_loaded() -> void:
	if not _skill_rows.is_empty():
		return
	_skill_rows = load_skill_rows(SKILL_DATA_CSV)

static func load_skill_rows(csv_path: String) -> Dictionary:
	var result: Dictionary = {}
	var file := FileAccess.open(csv_path, FileAccess.READ)
	if file == null:
		push_error("Failed to open skill CSV: %s" % csv_path)
		return result

	var header := file.get_csv_line()
	if header.is_empty():
		push_error("Skill CSV header is empty: %s" % csv_path)
		return result

	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.is_empty():
			continue
		if row.size() == 1 and String(row[0]).strip_edges() == "":
			continue

		var id := _value_by_name(header, row, "id").to_lower()
		if id == "" or id.begins_with("#"):
			continue

		result[id] = {
			"ap_cost":              _to_int(_value_by_name(header, row, "ap_cost"), 1),
			"cooldown_turns":      _to_int(_value_by_name(header, row, "cooldown_turns"), 0),
			"range":               _to_int(_value_by_name(header, row, "range"), 1),
			"area_radius":         _to_int(_value_by_name(header, row, "area_radius"), 0),
			"target_type":         _parse_target_type(_value_by_name(header, row, "target_type")),
			"effect_pattern":      _parse_effect_pattern(_value_by_name(header, row, "effect_pattern")),
			"damage_type":         _parse_damage_type(_value_by_name(header, row, "damage_type")),
			"base_damage":         _to_int(_value_by_name(header, row, "base_damage"), 0),
			"damage_multiplier":   _to_float(_value_by_name(header, row, "damage_multiplier"), 1.0),
			"knockback_force":     _to_int(_value_by_name(header, row, "knockback_force"), 0),
			"can_target_empty_cell": _to_bool(_value_by_name(header, row, "can_target_empty_cell"), false),
			"surface_effect":      _value_by_name(header, row, "surface_effect"),
			"surface_effect_when_hit": _value_by_name(header, row, "surface_effect_when_hit"),
		}

	return result

static func _apply_row(skill: SkillData, row: Dictionary) -> void:
	skill.ap_cost             = int(row.get("ap_cost", skill.ap_cost))
	skill.cooldown_turns      = int(row.get("cooldown_turns", skill.cooldown_turns))
	skill.range               = int(row.get("range", skill.range))
	skill.area_radius         = int(row.get("area_radius", skill.area_radius))
	skill.target_type         = row.get("target_type", skill.target_type) as SkillData.TargetType
	skill.set("effect_pattern", int(row.get("effect_pattern", skill.effect_pattern)))
	skill.damage_type         = row.get("damage_type", skill.damage_type) as SkillData.DamageType
	skill.base_damage         = int(row.get("base_damage", skill.base_damage))
	skill.damage_multiplier   = float(row.get("damage_multiplier", skill.damage_multiplier))
	skill.knockback_force     = int(row.get("knockback_force", skill.knockback_force))
	skill.can_target_empty_cell = bool(row.get("can_target_empty_cell", skill.can_target_empty_cell))
	skill.surface_effect      = String(row.get("surface_effect", skill.surface_effect))
	skill.surface_effect_when_hit = String(row.get("surface_effect_when_hit", skill.surface_effect_when_hit))

static func _parse_effect_pattern(text: String) -> int:
	match text.strip_edges().to_lower():
		"front_sweep_3", "1": return 1
		_:                    return 0

static func _parse_target_type(text: String) -> SkillData.TargetType:
	match text.strip_edges().to_lower():
		"single":          return SkillData.TargetType.SINGLE_ENEMY
		"single_enemy", "0": return SkillData.TargetType.SINGLE_ENEMY
		"single_ally",  "1": return SkillData.TargetType.SINGLE_ALLY
		"area",         "2": return SkillData.TargetType.AREA
		"self",         "3": return SkillData.TargetType.SELF
		"line",         "4": return SkillData.TargetType.LINE
		_:                   return SkillData.TargetType.SINGLE_ENEMY

static func _parse_damage_type(text: String) -> SkillData.DamageType:
	match text.strip_edges().to_lower():
		"physical",  "0": return SkillData.DamageType.PHYSICAL
		"fire",      "1": return SkillData.DamageType.FIRE
		"ice",       "2": return SkillData.DamageType.ICE
		"lightning", "3": return SkillData.DamageType.LIGHTNING
		"heal",      "4": return SkillData.DamageType.HEAL
		_:               return SkillData.DamageType.PHYSICAL

static func _value_by_name(header: Array, row: Array, name: String) -> String:
	var idx := header.find(name)
	if idx == -1:
		return ""
	if idx >= row.size():
		return ""
	return String(row[idx]).strip_edges()

static func _to_int(text: String, fallback: int) -> int:
	if text == "":
		return fallback
	if text.is_valid_int():
		return int(text)
	return fallback

static func _to_float(text: String, fallback: float) -> float:
	if text == "":
		return fallback
	if text.is_valid_float():
		return float(text)
	return fallback

static func _to_bool(text: String, fallback: bool) -> bool:
	if text == "":
		return fallback
	match text.to_lower():
		"1", "true", "yes", "y":
			return true
		"0", "false", "no", "n":
			return false
		_:
			return fallback