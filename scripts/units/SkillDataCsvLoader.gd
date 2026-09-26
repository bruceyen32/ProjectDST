## SkillDataCsvLoader.gd — 從 CSV 載入技能數值，並覆蓋到基礎 SkillData 資源
extends RefCounted

const SKILL_PATHS := {
	# ── WARRIOR ──────────────────────────────────────────────────────────────
	"warrior_shoulder_charge": "res://resources/units/skills/skill_warrior_shoulder_charge.tres",
	"warrior_heavy_suppression": "res://resources/units/skills/skill_warrior_heavy_suppression.tres",
	"warrior_challenge_roar": "res://resources/units/skills/skill_warrior_challenge_roar.tres",
	"warrior_shield_stance": "res://resources/units/skills/skill_warrior_shield_stance.tres",
	"warrior_guard_oath": "res://resources/units/skills/skill_warrior_guard_oath.tres",
	"warrior_line_counter": "res://resources/units/skills/skill_warrior_line_counter.tres",
	"warrior_indomitable_counterattack": "res://resources/units/skills/skill_warrior_indomitable_counterattack.tres",
	"warrior_push": "res://resources/units/skills/skill_push.tres",
	"warrior_sweep": "res://resources/units/skills/skill_slash.tres",
	"warrior_formation_execution": "res://resources/units/skills/skill_warrior_formation_execution.tres",
	"warrior_cliff_crash": "res://resources/units/skills/skill_warrior_cliff_crash.tres",
	"warrior_cliff_execution": "res://resources/units/skills/skill_warrior_cliff_execution.tres",
	"warrior_anchor_roar": "res://resources/units/skills/skill_warrior_anchor_roar.tres",
	"warrior_iron_pin": "res://resources/units/skills/skill_iron_pin.tres",
	"warrior_shield_step": "res://resources/units/skills/skill_shield_step.tres",
	"warrior_wall_raise": "res://resources/units/skills/skill_wall_raise.tres",
	"warrior_wall_sentence": "res://resources/units/skills/skill_wall_sentence.tres",
	"warrior_seismic_guard": "res://resources/units/skills/skill_seismic_guard.tres",
	"warrior_breach_hook": "res://resources/units/skills/skill_breach_hook.tres",
	# ── ENEMY ────────────────────────────────────────────────────────────────
	"enemy_warrior_heavy_charge": "res://resources/units/skills/skill_enemy_warrior_heavy_charge.tres",
	"enemy_warrior_guard": "res://resources/units/skills/skill_enemy_warrior_guard.tres",
	"enemy_trap_push": "res://resources/units/skills/skill_enemy_trap_push.tres",
	"enemy_trap_heavy_throw": "res://resources/units/skills/skill_enemy_trap_heavy_throw.tres",
	"enemy_boar_charge": "res://resources/units/skills/skill_enemy_boar_charge.tres",
	"enemy_cinder_bolt": "res://resources/units/skills/skill_enemy_cinder_bolt.tres",
	"enemy_cinder_charge": "res://resources/units/skills/skill_enemy_cinder_charge.tres",
	"enemy_cinder_ignite": "res://resources/units/skills/skill_enemy_cinder_ignite.tres",
	"enemy_swamp_waterstep": "res://resources/units/skills/skill_enemy_swamp_waterstep.tres",
	"enemy_swamp_jab": "res://resources/units/skills/skill_enemy_swamp_jab.tres",
	"enemy_sentinel_shot": "res://resources/units/skills/skill_enemy_sentinel_shot.tres",
	"enemy_resonance_pulse": "res://resources/units/skills/skill_enemy_resonance_pulse.tres",
	"enemy_spore_mud": "res://resources/units/skills/skill_enemy_spore_mud.tres",
	"enemy_mist_phase_step": "res://resources/units/skills/skill_enemy_mist_phase_step.tres",
	"enemy_raise_dead": "res://resources/units/skills/skill_enemy_raise_dead.tres",
	# ── MAGE ─────────────────────────────────────────────────────────────────
	"mage_fireball": "res://resources/units/skills/skill_fireball.tres",
	"mage_frost_fan": "res://resources/units/skills/skill_mage_frost_fan.tres",
	"mage_thunder_lance": "res://resources/units/skills/skill_thunder_lance.tres",
	"mage_teleport": "res://resources/units/skills/skill_teleport.tres",
	"mage_flame_resonance": "res://resources/units/skills/skill_mage_flame_resonance.tres",
	"mage_ice_crystal_shatter": "res://resources/units/skills/skill_mage_ice_crystal_shatter.tres",
	"mage_lightning_grid_lock": "res://resources/units/skills/skill_mage_lightning_grid_lock.tres",
	"mage_molten_core_bombardment": "res://resources/units/skills/skill_mage_molten_core_bombardment.tres",
	"mage_ice_coffin": "res://resources/units/skills/skill_mage_ice_coffin.tres",
	"mage_thunder_prison_pressure": "res://resources/units/skills/skill_mage_thunder_prison_pressure.tres",
	"mage_steam_veil": "res://resources/units/skills/skill_steam_veil.tres",
	"mage_ice_bridge": "res://resources/units/skills/skill_ice_bridge.tres",
	"mage_delayed_detonation": "res://resources/units/skills/skill_delayed_detonation.tres",
	"mage_tempest_drop": "res://resources/units/skills/skill_tempest_drop.tres",
	"mage_phase_mortar": "res://resources/units/skills/skill_phase_mortar.tres",
	# ── SHAMAN ───────────────────────────────────────────────────────────────
	"shaman_earthvein_shock": "res://resources/units/skills/skill_shaman_earthvein_shock.tres",
	"shaman_gale_line": "res://resources/units/skills/skill_shaman_gale_line.tres",
	"shaman_earth_lift": "res://resources/units/skills/skill_shaman_earth_lift.tres",
	"shaman_rock_stairs": "res://resources/units/skills/skill_shaman_rock_stairs.tres",
	"shaman_rock_ridge": "res://resources/units/skills/skill_shaman_rock_ridge.tres",
	"shaman_sinkhole_basin": "res://resources/units/skills/skill_shaman_sinkhole_basin.tres",
	"shaman_worldwind": "res://resources/units/skills/skill_shaman_worldwind.tres",
	"shaman_volcanic_eruption": "res://resources/units/skills/skill_shaman_volcanic_eruption.tres",
	"shaman_earthquake": "res://resources/units/skills/skill_shaman_earthquake.tres",
	# ── ROGUE ────────────────────────────────────────────────────────────────
	"rogue_tar_flask": "res://resources/units/skills/skill_rogue_tar_flask.tres",
	"rogue_ambush_stab": "res://resources/units/skills/skill_rogue_ambush_stab.tres",
	"rogue_shadow_feint": "res://resources/units/skills/skill_rogue_shadow_feint.tres",
	"rogue_hook_pull": "res://resources/units/skills/skill_hook_pull.tres",
	"rogue_veil_reserve": "res://resources/units/skills/skill_rogue_veil_reserve.tres",
	"rogue_mist_step": "res://resources/units/skills/skill_rogue_mist_step.tres",
	"rogue_hunter_mark": "res://resources/units/skills/skill_rogue_hunter_mark.tres",
	"rogue_silent_cut": "res://resources/units/skills/skill_rogue_silent_cut.tres",
	"rogue_mist_barrage": "res://resources/units/skills/skill_rogue_mist_barrage.tres",
	"rogue_throat_execution": "res://resources/units/skills/skill_rogue_throat_execution.tres",
	"rogue_night_return": "res://resources/units/skills/skill_rogue_night_return.tres",
	"rogue_shadow_stab": "res://resources/units/skills/skill_shadow_stab.tres",
	"rogue_poison_edge": "res://resources/units/skills/skill_poison_edge.tres",
	"rogue_oil_skate": "res://resources/units/skills/skill_oil_skate.tres",
	"rogue_chain_drag": "res://resources/units/skills/skill_chain_drag.tres",
	"rogue_wire_trip": "res://resources/units/skills/skill_wire_trip.tres",
	"rogue_shadow_exchange": "res://resources/units/skills/skill_shadow_exchange.tres",
	"rogue_predator_arc": "res://resources/units/skills/skill_predator_arc.tres",
	"rogue_night_harvest": "res://resources/units/skills/skill_night_harvest.tres",
	# ── CLERIC ───────────────────────────────────────────────────────────────
	"cleric_holy_mend": "res://resources/units/skills/skill_holy_mend.tres",
	"cleric_sanctify_rain": "res://resources/units/skills/skill_sanctify_rain.tres",
	"cleric_ap_tithe": "res://resources/units/skills/skill_ap_tithe.tres",
	"cleric_guiding_lift": "res://resources/units/skills/skill_guiding_lift.tres",
	"cleric_consecrated_lane": "res://resources/units/skills/skill_consecrated_lane.tres",
	"cleric_vow_of_intercept": "res://resources/units/skills/skill_vow_of_intercept.tres",
	"cleric_clockwork_benediction": "res://resources/units/skills/skill_clockwork_benediction.tres",
	"cleric_last_light": "res://resources/units/skills/skill_last_light.tres",
	"cleric_order_reset": "res://resources/units/skills/skill_cleric_order_reset.tres",
	"cleric_tidal_benediction": "res://resources/units/skills/skill_cleric_tidal_benediction.tres",
}

const SKILL_DATA_CSV := "res://resources/units/skills/skill_data.csv"
const SKILL_TAG_ALIGNMENT_CSV := "res://resources/units/skills/skill_tag_alignment.csv"

static var _skill_rows: Dictionary = {}
static var _skill_tags_by_id: Dictionary = {}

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
	_apply_effect_tags(skill, key)
	return skill

static func get_skill_tags(skill_id: String) -> Array[String]:
	_ensure_skill_tags_loaded()
	var key := skill_id.strip_edges().to_lower()
	if key == "" or not _skill_tags_by_id.has(key):
		return []
	return (_skill_tags_by_id.get(key, []) as Array).duplicate()

static func append_skill_tags_to_description(skill_id: String, description_text: String) -> String:
	var tags := get_skill_tags(skill_id)
	if tags.is_empty():
		return description_text
	var localized_tags := get_localized_skill_tags(skill_id)
	var tags_line := "%s%s" % [
		GameText.text("skill.tags_prefix", "Skill Tags: "),
		" ".join(localized_tags),
	]
	if description_text.strip_edges() == "":
		return tags_line
	return "%s\n%s" % [description_text, tags_line]

static func append_skill_tags_to_skill_description(skill: SkillData) -> String:
	if skill == null:
		return ""
	var skill_id := _skill_id_from_skill_data(skill)
	return append_skill_tags_to_description(skill_id, String(skill.get_display_description()))

static func get_skill_tags_from_skill(skill: SkillData) -> Array[String]:
	if skill == null:
		return []
	var skill_id := _skill_id_from_skill_data(skill)
	return get_skill_tags(skill_id)

static func get_localized_skill_tags(skill_id: String) -> Array[String]:
	var localized: Array[String] = []
	for raw_tag in get_skill_tags(skill_id):
		localized.append(get_localized_tag(raw_tag))
	return localized

static func get_localized_tag(raw_tag: String) -> String:
	var tag_key := _canonical_tag_key(raw_tag)
	if tag_key == "":
		return ""
	var fallback := tag_key.replace("_", " ").capitalize()
	return "[%s]" % GameText.text("skill.tag.%s" % tag_key, fallback)

static func get_localized_tag_text(raw_tag: String) -> String:
	var tag_key := _canonical_tag_key(raw_tag)
	if tag_key == "":
		return ""
	var fallback := tag_key.replace("_", " ").capitalize()
	return GameText.text("skill.tag.%s" % tag_key, fallback)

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

static func _ensure_skill_tags_loaded() -> void:
	if not _skill_tags_by_id.is_empty():
		return
	_skill_tags_by_id = _load_skill_tags_csv(SKILL_TAG_ALIGNMENT_CSV)

static func _load_skill_tags_csv(csv_path: String) -> Dictionary:
	var result: Dictionary = {}
	var file := FileAccess.open(csv_path, FileAccess.READ)
	if file == null:
		push_warning("Skill tag alignment CSV not found: %s" % csv_path)
		return result

	var header := file.get_csv_line()
	if header.is_empty():
		return result

	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.is_empty():
			continue
		if row.size() == 1 and String(row[0]).strip_edges() == "":
			continue

		var skill_id := _value_by_name_any(header, row, ["skill_family_id", "id"]).to_lower()
		if skill_id == "" or skill_id.begins_with("#"):
			continue
		var tags_cell := _value_by_name_any(header, row, ["核心標籤", "core_tags", "tags"])
		var tags := _parse_tag_cell(tags_cell)
		if tags.is_empty():
			continue
		result[skill_id] = tags

	return result

static func _parse_tag_cell(tags_cell: String) -> Array[String]:
	var raw := tags_cell.strip_edges()
	if raw == "":
		return []
	var result: Array[String] = []
	for part in raw.split("|", false):
		var token := _canonical_tag_text(String(part))
		if token == "":
			continue
		result.append(token)
	return result

static func _canonical_tag_text(raw_tag: String) -> String:
	var key := _canonical_tag_key(raw_tag)
	if key == "":
		return ""
	return "[%s]" % key

static func _canonical_tag_key(raw_tag: String) -> String:
	var key := raw_tag.strip_edges().to_lower()
	if key == "":
		return ""
	key = key.trim_prefix("[").trim_suffix("]")
	if key == "":
		return ""
	return key

static func _skill_id_from_skill_data(skill: SkillData) -> String:
	if skill == null:
		return ""
	var desc_key := String(skill.description_key).strip_edges().to_lower()
	if desc_key.begins_with("skill.") and desc_key.ends_with(".desc"):
		return desc_key.trim_prefix("skill.").trim_suffix(".desc")
	var name_key := String(skill.skill_name_key).strip_edges().to_lower()
	if name_key.begins_with("skill.") and name_key.ends_with(".name"):
		return name_key.trim_prefix("skill.").trim_suffix(".name")
	return ""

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
			"ignore_line_of_sight": _to_bool(_value_by_name(header, row, "ignore_line_of_sight"), false),
			"surface_effect":      _value_by_name(header, row, "surface_effect"),
			"surface_effect_when_hit": _value_by_name(header, row, "surface_effect_when_hit"),
			"line_path_mode":       _parse_line_path_mode(_value_by_name(header, row, "line_path_mode")),
			"implementation_status": _parse_implementation_status(_value_by_name(header, row, "implementation_status")),
			"effect_tags":           _parse_tag_cell(_value_by_name(header, row, "effect_tags")),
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
	skill.ignore_line_of_sight  = bool(row.get("ignore_line_of_sight", skill.ignore_line_of_sight))
	skill.surface_effect      = String(row.get("surface_effect", skill.surface_effect))
	skill.surface_effect_when_hit = String(row.get("surface_effect_when_hit", skill.surface_effect_when_hit))
	skill.line_path_mode       = int(row.get("line_path_mode", skill.line_path_mode)) as SkillData.LinePathMode
	skill.implementation_status   = int(row.get("implementation_status", skill.implementation_status)) as SkillData.ImplementationStatus
	var explicit_tags = row.get("effect_tags", [])
	if typeof(explicit_tags) == TYPE_ARRAY:
		var merged_tags := PackedStringArray(skill.effect_tags)
		for raw_tag in explicit_tags:
			var tag := _canonical_tag_key(String(raw_tag))
			if not tag.is_empty() and not merged_tags.has(tag):
				merged_tags.append(tag)
		skill.effect_tags = merged_tags

static func _apply_effect_tags(skill: SkillData, skill_id: String) -> void:
	var tags: Array[String] = []
	for raw_tag in skill.effect_tags:
		var existing := _canonical_tag_key(String(raw_tag))
		if not existing.is_empty() and not tags.has(existing):
			tags.append(existing)
	for raw_tag in get_skill_tags(skill_id):
		var aligned := _canonical_tag_key(String(raw_tag))
		if not aligned.is_empty() and not tags.has(aligned):
			tags.append(aligned)
	var damage_tag := _damage_type_tag(skill.damage_type)
	if not damage_tag.is_empty() and not tags.has(damage_tag):
		tags.append(damage_tag)
	skill.effect_tags = PackedStringArray(tags)

static func _damage_type_tag(damage_type: SkillData.DamageType) -> String:
	match damage_type:
		SkillData.DamageType.FIRE: return "fire"
		SkillData.DamageType.ICE: return "ice"
		SkillData.DamageType.LIGHTNING: return "lightning"
		SkillData.DamageType.HEAL: return "heal"
		_: return "physical"

static func _parse_effect_pattern(text: String) -> int:
	match text.strip_edges().to_lower():
		"front_sweep_3", "1": return 1
		"ridge_arc", "2": return 2
		_:                    return 0

static func _parse_line_path_mode(text: String) -> int:
	match text.strip_edges().to_lower():
		"target_shortest_extend", "1": return SkillData.LinePathMode.TARGET_SHORTEST_EXTEND
		_:                              return SkillData.LinePathMode.FIXED_DIRECTION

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

static func _value_by_name_any(header: Array, row: Array, names: Array[String]) -> String:
	for name in names:
		var value := _value_by_name(header, row, name)
		if value != "":
			return value
	return ""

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

static func _parse_implementation_status(text: String) -> SkillData.ImplementationStatus:
	match text.strip_edges().to_lower():
		"partial", "1":  return SkillData.ImplementationStatus.PARTIAL
		"stub", "2":     return SkillData.ImplementationStatus.STUB
		"deprecated", "3": return SkillData.ImplementationStatus.DEPRECATED
		_:               return SkillData.ImplementationStatus.COMPLETE
