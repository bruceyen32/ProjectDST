## UnitDataCsvLoader.gd — 從單一 CSV 載入角色資料為 UnitData
extends RefCounted

const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")
const ClassDataLoader    = preload("res://scripts/units/ClassDataLoader.gd")
const UNIT_DATA_TRES_DIR := "res://resources/units"

static func load_units(csv_path: String) -> Dictionary:
	var result: Dictionary = {}
	var file := FileAccess.open(csv_path, FileAccess.READ)
	if file == null:
		push_warning("Failed to open unit CSV: %s, fallback to .tres unit data." % csv_path)
		return _load_units_from_tres_directory()

	var header := file.get_csv_line()
	if header.is_empty():
		push_warning("Unit CSV header is empty: %s, fallback to .tres unit data." % csv_path)
		return _load_units_from_tres_directory()

	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.is_empty():
			continue
		if row.size() == 1 and String(row[0]).strip_edges() == "":
			continue

		var id := _value_by_name(header, row, "id")
		if id == "" or id.begins_with("#"):
			continue

		var d := UnitData.new()
		d.unit_id = id
		d.unit_name_key = _value_by_name(header, row, "unit_name_key")
		d.unit_name = _value_by_name(header, row, "fallback_unit_name")
		d.visual_id = _value_by_name(header, row, "visual_id")
		if d.visual_id == "":
			d.visual_id = id
		d.team = _to_int(_value_by_name(header, row, "team"), 0)
		d.max_hp = _to_int(_value_by_name(header, row, "max_hp"), 100)
		d.attack = _to_int(_value_by_name(header, row, "attack"), 20)
		d.defense = _to_int(_value_by_name(header, row, "defense"), 5)
		d.move_range = _to_int(_value_by_name(header, row, "move_range"), 4)
		d.attack_range = _to_int(_value_by_name(header, row, "attack_range"), 1)
		d.jump_height = _to_int(_value_by_name(header, row, "jump_height"), 2)
		d.is_flying = _to_int(_value_by_name(header, row, "is_flying"), 0) == 1
		d.max_ap = _to_int(_value_by_name(header, row, "max_ap"), 4)
		d.ap_per_turn = _to_int(_value_by_name(header, row, "ap_per_turn"), 4)
		d.move_ap_cost = _to_int(_value_by_name(header, row, "move_ap_cost"), 1)
		d.move_rate = _to_int(_value_by_name(header, row, "move_rate"), 3)
		d.speed = _to_int(_value_by_name(header, row, "speed"), 10)
		d.str_stat = _to_int(_value_by_name(header, row, "str_stat"), 0)
		d.dex_stat = _to_int(_value_by_name(header, row, "dex_stat"), 0)
		d.con_stat = _to_int(_value_by_name(header, row, "con_stat"), 0)
		d.int_stat = _to_int(_value_by_name(header, row, "int_stat"), 0)
		d.wis_stat = _to_int(_value_by_name(header, row, "wis_stat"), 0)
		d.cha_stat = _to_int(_value_by_name(header, row, "cha_stat"), 0)
		d.enemy_family = _value_by_name(header, row, "enemy_family")
		d.core_question_rel = _value_by_name(header, row, "core_question_rel")
		d.level_band = _value_by_name(header, row, "level_band")
		d.creature_type = _value_by_name(header, row, "creature_type")
		d.combat_role = _value_by_name(header, row, "combat_role")
		d.environment_profile = _value_by_name(header, row, "environment_profile")
		if d.environment_profile.is_empty():
			d.environment_profile = "none"
		d.threat_tier = _value_by_name(header, row, "threat_tier")
		d.enemy_trait_profile_id = _value_by_name(header, row, "enemy_trait_profile_id")
		if d.enemy_trait_profile_id.is_empty() and d.team == 1:
			d.enemy_trait_profile_id = id
		d.enemy_trait_profile = EnemyTraitProfileCatalog.load_profile(d.enemy_trait_profile_id)
		_apply_trait_identity_defaults(d)
		d.ai_behavior_tag = _value_by_name(header, row, "ai_behavior_tag")
		d.ai_config_id = _value_by_name(header, row, "ai_config_id")
		if d.ai_config_id.is_empty() and d.team == 1:
			d.ai_config_id = _planned_enemy_ai_config_id(id, d.ai_behavior_tag)
		d.ai_config = EnemyAIUnitConfigCatalog.load_config(d.ai_config_id)
		d.ai_profile_id = _value_by_name(header, row, "ai_profile_id")
		d.ai_modifier_ids = _parse_string_list(_value_by_name(header, row, "ai_modifier_ids"))

		# 技能載入：優先使用 class_id 對應的職業技能庫；無職業時回退至 skills 欄
		var cid := _value_by_name(header, row, "class_id")
		d.class_id = cid
		if cid != "":
			var cdata := ClassDataLoader.find_class(cid)
			if cdata != null:
				d.skills = cdata.base_skills.duplicate()
			else:
				push_warning("Unknown class_id '%s' for unit: %s, falling back to skills column" % [cid, id])
				d.skills = _parse_skills(_value_by_name(header, row, "skills"))
		else:
			d.skills = _parse_skills(_value_by_name(header, row, "skills"))

		result[id] = d

	return result

static func _planned_enemy_ai_config_id(unit_id: String, fallback_id: String) -> String:
	var planned_configs := {
		"enemy_goblin_minion": "pressure_melee", "enemy_boar": "pressure_melee",
		"enemy_cinder_mote": "zone_controller", "enemy_cinder_warden": "pressure_melee", "enemy_cinder_caller": "zone_controller",
		"enemy_swamp_whelp": "pressure_melee", "enemy_swamp_hunter": "anti_mobility", "enemy_clockwork_sentinel": "ranged_controller",
		"enemy_skeleton": "pressure_melee", "enemy_skeleton_priest": "support_summon", "enemy_mist_wraith": "anti_mobility",
		"enemy_spore_pod": "zone_controller", "enemy_spore_shepherd": "zone_controller", "enemy_ice_shell": "zone_controller",
		"enemy_earthvein_guard": "guardian",
	}
	return String(planned_configs.get(unit_id, unit_id))

static func _load_units_from_tres_directory() -> Dictionary:
	var result: Dictionary = {}
	var dir := DirAccess.open(UNIT_DATA_TRES_DIR)
	if dir == null:
		push_error("Failed to open unit data dir: %s" % UNIT_DATA_TRES_DIR)
		return result

	dir.list_dir_begin()
	while true:
		var file_name := dir.get_next()
		if file_name == "":
			break
		if dir.current_is_dir():
			continue
		if not file_name.ends_with(".tres"):
			continue

		var id := file_name.trim_suffix(".tres")
		if id.is_empty():
			continue

		var full_path := "%s/%s" % [UNIT_DATA_TRES_DIR, file_name]
		var data = load(full_path)
		if data == null or not (data is UnitData):
			continue

		var unit_data := (data as UnitData).duplicate(true) as UnitData
		if unit_data.unit_id.is_empty():
			unit_data.unit_id = id
		if unit_data.ai_config == null:
			if unit_data.ai_config_id.is_empty() and unit_data.team == 1:
				unit_data.ai_config_id = id
			unit_data.ai_config = EnemyAIUnitConfigCatalog.load_config(unit_data.ai_config_id)
		if unit_data.enemy_trait_profile == null:
			if unit_data.enemy_trait_profile_id.is_empty() and unit_data.team == 1:
				unit_data.enemy_trait_profile_id = id
			unit_data.enemy_trait_profile = EnemyTraitProfileCatalog.load_profile(unit_data.enemy_trait_profile_id)
		_apply_trait_identity_defaults(unit_data)
		result[id] = unit_data

	dir.list_dir_end()
	return result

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

static func _parse_skills(text: String) -> Array:
	var out: Array = []
	if text == "":
		return out

	var tokens := text.split("|", false)
	for token in tokens:
		var key := String(token).strip_edges().to_lower()
		if key == "":
			continue
		var skill := SkillDataCsvLoader.load_skill(key)
		if skill != null:
			out.append(skill)
	return out

static func _parse_string_list(text: String) -> Array[String]:
	var out: Array[String] = []
	for token in text.split("|", false):
		var value := String(token).strip_edges().to_lower()
		if not value.is_empty() and not out.has(value):
			out.append(value)
	return out

static func _apply_trait_identity_defaults(data: UnitData) -> void:
	if data == null or data.enemy_trait_profile == null:
		return
	var profile_creature_type := data.enemy_trait_profile.creature_type.strip_edges().to_lower()
	if not profile_creature_type.is_empty():
		if not data.creature_type.is_empty() and data.creature_type.strip_edges().to_lower() != profile_creature_type:
			push_warning("Unit '%s' creature_type '%s' overridden by trait profile '%s'." % [data.unit_id, data.creature_type, profile_creature_type])
		data.creature_type = profile_creature_type
	if data.environment_profile.is_empty() or data.environment_profile == "none":
		data.environment_profile = data.enemy_trait_profile.environment_profile
