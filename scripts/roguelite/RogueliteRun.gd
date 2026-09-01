extends Node

@onready var EventBus: Node = get_node("/root/EventBus")

const MODE_DATA_PATH := "res://resources/roguelite/roguelite_mode.json"
const DEFAULT_CORE_CONFIG_PATH := "res://resources/roguelite/roguelite_core_config.tres"
const DEFAULT_RANDOM_RECRUIT_PATH := "res://resources/roguelite/roguelite_random_recruit_generation.json"
const DEFAULT_BATTLE_PROFILES_CSV_PATH := "res://resources/roguelite/roguelite_battle_profiles.csv"
const DEFAULT_DRAFT_ENTRIES_CSV_PATH := "res://resources/roguelite/roguelite_draft_entries.csv"
const DEFAULT_PASSIVE_SKILLS_CSV_PATH := "res://resources/roguelite/roguelite_passive_skills.csv"
const DEFAULT_RELICS_CSV_PATH := "res://resources/roguelite/roguelite_relics.csv"
const DEFAULT_NODES_PATH := "res://resources/roguelite/roguelite_nodes.json"
const DEFAULT_TOWER_GENERATION_PATH := "res://resources/roguelite/roguelite_tower_generation.json"
const DEFAULT_THEME_ARCS_CSV_PATH := "res://resources/roguelite/roguelite_theme_arcs.csv"
const DEFAULT_THEME_ENCOUNTERS_CSV_PATH := "res://resources/roguelite/roguelite_theme_encounters.csv"
const BATTLE_DIFFICULTY_CONFIG_PATH := "res://resources/roguelite/roguelite_battle_difficulty.tres"
const UNIT_DATA_CSV := "res://resources/units/unit_data.csv"
const TOWN_SCENE := "res://scenes/roguelite/RogueliteMagicalSpaceScene.tscn"
const TOWER_SCENE := "res://scenes/roguelite/RogueliteTowerScene.tscn"
const DRAFT_SCENE := "res://scenes/roguelite/RogueliteDraftScene.tscn"
const BATTLE_SCENE := "res://scenes/battle/AreaNodeEncounterBattleScene.tscn"
const FIXED_HERO_PARTY: Array[String] = ["player_warrior", "player_mage", "player_cleric", "player_rogue"]
const FIXED_HERO_CLASS_POOL: Array[String] = ["warrior", "mage", "cleric", "rogue"]
const HERO_UNIT_ID_BY_CLASS := {
	"warrior": "player_warrior",
	"mage": "player_mage",
	"cleric": "player_cleric",
	"rogue": "player_rogue",
	"shaman": "player_shaman",
}
const MIN_DRAFT_CLASS_VARIETY := 3
const DRAFT_SKILL_SLOT_COUNT := 3
const TEAM_PASSIVE_SLOT_COUNT := 4
const STARTING_SKILL_CANDIDATES := {
	"warrior": ["warrior_shoulder_charge", "warrior_challenge_roar", "warrior_shield_stance"],
	"mage": ["mage_fireball", "mage_frost_fan", "mage_thunder_lance"],
	"rogue": ["rogue_tar_flask", "rogue_ambush_stab", "rogue_shadow_feint"],
	"cleric": ["cleric_holy_mend", "cleric_sanctify_rain", "cleric_ap_tithe"],
	"shaman": ["shaman_earthvein_shock", "shaman_gale_line", "shaman_earth_lift"],
}
## 依 14 號技能池設計：起始技能在首層後可出現；中期、稀有與後期
## 技能分別從第 3、5、7 層起進入五選二池。
const DRAFT_SKILL_MIN_FLOOR := {
	"warrior_heavy_suppression": 3,
	"warrior_sweep": 3,
	"warrior_guard_oath": 3,
	"warrior_line_counter": 5,
	"warrior_formation_execution": 5,
	"warrior_indomitable_counterattack": 5,
	"warrior_cliff_crash": 7,
	"warrior_cliff_execution": 7,
	"warrior_anchor_roar": 7,
	"mage_teleport": 3,
	"mage_flame_resonance": 3,
	"mage_ice_crystal_shatter": 3,
	"mage_lightning_grid_lock": 3,
	"mage_molten_core_bombardment": 5,
	"mage_ice_coffin": 5,
	"mage_thunder_prison_pressure": 5,
	"rogue_veil_reserve": 3,
	"rogue_mist_step": 3,
	"rogue_hunter_mark": 3,
	"rogue_silent_cut": 3,
	"rogue_mist_barrage": 5,
	"rogue_throat_execution": 5,
	"rogue_night_return": 5,
	"cleric_guiding_lift": 3,
	"cleric_consecrated_lane": 3,
	"cleric_vow_of_intercept": 3,
	"cleric_last_light": 5,
	"cleric_order_reset": 5,
	"cleric_tidal_benediction": 5,
}
const PASSIVE_RELEVANCE_TAGS := {
	"passive_shove_stagger": ["[displace]"], "passive_shockwave": ["[collision]"], "passive_shove_extension": ["[displace]"],
	"passive_pin_punish": ["[root]"], "passive_stagger_pursuit": ["[off_balance]"], "passive_flash_ignition": ["[fire_surface]", "[oil_surface]"],
	"passive_conductance": ["[shock]", "[water_surface]"], "passive_ember_spread": ["[fire]", "[fire_surface]"],
	"passive_frozen_sentence": ["[frozen]"], "passive_steam_screen": ["[steam]", "[dash]"],
	"passive_shadow_mark": ["[backstab]"], "passive_dash_ambush": ["[dash]"], "passive_execution_siphon": ["[execute]"],
	"passive_execution_relay": ["[execute]"], "passive_reactive_guard": ["[guard]", "[intercept]"],
	"passive_sacred_mending": ["[heal]", "[holy_surface]"], "passive_holy_footing": ["[holy_surface]"],
	"passive_tidal_shelter": ["[water_surface]", "[heal]"], "passive_high_ground_pressure": ["[high_ground]", "[jump_down]"],
	"passive_descent_impact": ["[displace]", "[high_ground]"], "passive_windborne_flame": ["[wind]", "[fire_surface]"],
	"passive_surface_tide": ["[surface_expand]"], "passive_reach_extend": ["[ranged]"], "passive_area_surge": ["[aoe]"],
}

const UnitDataCsvLoader = preload("res://scripts/units/UnitDataCsvLoader.gd")
const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")
const ClassDataLoader = preload("res://scripts/units/ClassDataLoader.gd")
const UnitDataClass = preload("res://scripts/units/UnitData.gd")
const RandomMapGeneratorScript = preload("res://scripts/battle/RandomMapGenerator.gd")
const RogueliteBattleDifficultyConfig = preload("res://scripts/roguelite/RogueliteBattleDifficultyConfig.gd")
const RogueliteBattleDifficultyRule = preload("res://scripts/roguelite/RogueliteBattleDifficultyRule.gd")
const RogueliteCoreConfig = preload("res://scripts/roguelite/RogueliteCoreConfig.gd")

var _rng := RandomNumberGenerator.new()
var _mode_data: Dictionary = {}
var _unit_catalog: Dictionary = {}
var _runtime_unit_catalog: Dictionary = {}
var _battle_difficulty_rows: Array[Dictionary] = []
var _recent_summary: Dictionary = {}
var _persistent_state := {
	"pending_hero_class_reroll": false,
	"unlocked_hero_class_ids": ["warrior", "mage", "cleric", "rogue"],
}
var _run_state := _make_empty_run_state()
var _battle_dead_unit_ids: Array[String] = []

func _ready() -> void:
	_rng.randomize()
	_load_mode_data()
	call_deferred("_connect_event_bus")

func prepare_menu_entry() -> void:
	_load_mode_data()

func ensure_town_session() -> void:
	_load_mode_data()
	if is_run_over():
		# 本輪已結束（最終BOSS擊敗或全滅）：自動重置地圖與隊伍技能，進入下一輪
		start_next_run()
		return
	if not is_run_active():
		start_new_run()

func start_new_run() -> void:
	_load_mode_data()
	_run_state = _make_empty_run_state()
	_run_state["active"] = true
	_run_state["stage"] = "town"
	_run_state["max_party_size"] = FIXED_HERO_PARTY.size()
	_run_state["supplies"] = int(_mode_data.get("starting_supplies", 40))
	_run_state["completed_node_ids"] = [String(_mode_data.get("entry_node", "entry"))]
	_run_state["party_unit_states"] = {}
	_run_state["draft_choices"] = []
	_run_state["draft_picks_remaining"] = 0
	_run_state["relic_backpack"] = []
	_run_state["selected_node_id"] = ""
	_run_state["current_node_id"] = ""
	_run_state["casualty_records"] = []
	_run_state["cleared_floors"] = 0
	_run_state["runtime_units"] = {}
	_runtime_unit_catalog.clear()

	var normalized_party: Array[String] = []
	for unit_id in FIXED_HERO_PARTY:
		normalized_party.append(unit_id)
		_run_state["party_unit_states"][unit_id] = _make_default_unit_state()

	if EventBus != null and EventBus.has_method("set_party_unit_ids"):
		EventBus.set_party_unit_ids(normalized_party)

	if bool(_persistent_state.get("pending_hero_class_reroll", false)):
		_apply_pending_hero_class_reroll(normalized_party)
		_persistent_state["pending_hero_class_reroll"] = false
	_refresh_recruit_candidates()
	_build_run_nodes()
	_rebuild_accessible_nodes()

func start_next_run() -> void:
	_recent_summary.clear()
	start_new_run()

func is_run_active() -> bool:
	return bool(_run_state.get("active", false))

func is_run_over() -> bool:
	return String(_run_state.get("stage", "")) == "ended"

func get_mode_title() -> String:
	return GameText.text("roguelite.mode.title", "Roguelite Expedition")

func get_supplies() -> int:
	return int(_run_state.get("supplies", 0))

func get_max_party_size() -> int:
	return int(_run_state.get("max_party_size", 4))

func get_party_unit_ids() -> Array[String]:
	var result: Array[String] = []
	if EventBus != null and EventBus.has_method("get_party_unit_ids"):
		var ids: PackedStringArray = EventBus.get_party_unit_ids()
		for raw_id in ids:
			result.append(String(raw_id))
	return result

func get_party_composition_rows() -> Array[Dictionary]:
	var unlocked := get_unlocked_hero_class_ids()
	var party_ids := get_party_unit_ids()
	var rows: Array[Dictionary] = []
	for slot_index in range(get_max_party_size()):
		var unit_id := String(party_ids[slot_index]) if slot_index < party_ids.size() else ""
		var class_id := ""
		var unit_data = _resolve_unit_data_for_party(unit_id)
		if unit_data != null:
			class_id = String(unit_data.class_id).strip_edges().to_lower()
		rows.append({"slot_index": slot_index, "unit_id": unit_id, "class_id": class_id, "unlocked_class_ids": unlocked.duplicate()})
	return rows

func get_unlocked_hero_class_ids() -> Array[String]:
	var result: Array[String] = []
	for raw_class_id in _persistent_state.get("unlocked_hero_class_ids", FIXED_HERO_CLASS_POOL):
		var class_id := String(raw_class_id).strip_edges().to_lower()
		if HERO_UNIT_ID_BY_CLASS.has(class_id) and not result.has(class_id):
			result.append(class_id)
	return result

func unlock_hero_class_for_testing(class_id: String) -> Dictionary:
	var normalized := class_id.strip_edges().to_lower()
	if not HERO_UNIT_ID_BY_CLASS.has(normalized):
		return {"ok": false, "message": "Unknown hero class."}
	var unlocked := get_unlocked_hero_class_ids()
	if not unlocked.has(normalized):
		unlocked.append(normalized)
		_persistent_state["unlocked_hero_class_ids"] = unlocked
	return {"ok": true, "message": "%s unlocked." % _class_name_for_unit(normalized)}

func set_party_member_class(slot_index: int, class_id: String) -> Dictionary:
	if not is_run_active() or String(_run_state.get("stage", "")) != "town":
		return {"ok": false, "message": "Party can only be adjusted before departure."}
	if slot_index < 0 or slot_index >= get_max_party_size():
		return {"ok": false, "message": "Invalid party slot."}
	var normalized_class := class_id.strip_edges().to_lower()
	if not get_unlocked_hero_class_ids().has(normalized_class):
		return {"ok": false, "message": "That class is still locked."}
	var next_unit_id := String(HERO_UNIT_ID_BY_CLASS.get(normalized_class, ""))
	if next_unit_id.is_empty():
		return {"ok": false, "message": "No hero unit is configured for that class."}
	var party_ids := get_party_unit_ids()
	if party_ids.has(next_unit_id) and (slot_index >= party_ids.size() or String(party_ids[slot_index]) != next_unit_id):
		return {"ok": false, "message": "A party may only contain one of each class."}
	while party_ids.size() < get_max_party_size():
		party_ids.append("")
	party_ids[slot_index] = next_unit_id
	var normalized_party: Array[String] = []
	for raw_unit_id in party_ids:
		var unit_id := String(raw_unit_id).strip_edges().to_lower()
		if unit_id != "" and not normalized_party.has(unit_id):
			normalized_party.append(unit_id)
	if normalized_party.size() != get_max_party_size():
		return {"ok": false, "message": "Party must contain four distinct heroes."}
	var states: Dictionary = _run_state.get("party_unit_states", {})
	if not states.has(next_unit_id):
		states[next_unit_id] = _make_default_unit_state()
	_run_state["party_unit_states"] = states
	_runtime_unit_catalog.erase(next_unit_id)
	if EventBus != null and EventBus.has_method("set_party_unit_ids"):
		EventBus.set_party_unit_ids(normalized_party)
	return {"ok": true, "message": "%s joined the party." % _class_name_for_unit(normalized_class)}

func get_party_unit_data() -> Dictionary:
	_load_mode_data()
	if _unit_catalog.is_empty():
		_unit_catalog = UnitDataCsvLoader.load_units(UNIT_DATA_CSV)
	var result: Dictionary = {}
	for unit_id in get_party_unit_ids():
		var base_data = _resolve_unit_data_for_party(unit_id)
		if base_data == null:
			continue
		var copy = base_data.duplicate(true)
		var state: Dictionary = _get_party_unit_state(unit_id)
		_apply_state_to_unit_data(copy, state)
		result[unit_id] = copy
	return result

func get_recruit_candidates() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for raw_candidate in _run_state.get("recruit_candidates", []):
		if typeof(raw_candidate) == TYPE_DICTIONARY:
			result.append((raw_candidate as Dictionary).duplicate(true))
	return result

func recruit_unit(unit_id: String) -> Dictionary:
	return {"ok": false, "message": GameText.text("roguelite.town.recruit_locked", "The protagonist squad is fixed this run.")}

func can_depart_town() -> bool:
	return get_party_unit_ids().size() >= get_max_party_size() and is_starting_skill_selection_complete()

func is_starting_skill_selection_complete() -> bool:
	for unit_id in get_party_unit_ids():
		var slots := get_party_skill_slots(unit_id)
		if slots.is_empty() or String(slots[0]).strip_edges().is_empty():
			return false
	return true

func get_relic_backpack_rows() -> Array[Dictionary]:
	_load_mode_data()
	var rows: Array[Dictionary] = []
	for relic_id in _normalize_string_array(_run_state.get("relic_backpack", [])):
		var relic := _get_relic_definition(relic_id)
		rows.append({
			"relic_id": relic_id,
			"title": GameText.text(String(relic.get("title_key", "")), relic_id),
			"description": GameText.text(String(relic.get("desc_key", "")), ""),
			"passive_skill_ids": _normalize_string_array(relic.get("passive_skill_ids", [])),
			"active_skill_ids": _normalize_string_array(relic.get("active_skill_ids", [])),
		})
	return rows

func get_unit_relic_ids(unit_id: String) -> Array[String]:
	var uid := unit_id.strip_edges().to_lower()
	if uid == "":
		return []
	var state := _get_party_unit_state(uid)
	return _normalize_string_array(state.get("relic_ids", []))

func get_relic_display_name(relic_id: String) -> String:
	_load_mode_data()
	var rid := relic_id.strip_edges().to_lower()
	if rid == "":
		return ""
	var relic := _get_relic_definition(rid)
	if relic.is_empty():
		return rid
	return GameText.text(String(relic.get("title_key", "")), rid)

func equip_relic_to_unit(unit_id: String, relic_id: String) -> Dictionary:
	_load_mode_data()
	var uid := unit_id.strip_edges().to_lower()
	var rid := relic_id.strip_edges().to_lower()
	if uid == "" or rid == "":
		return {"ok": false, "message": GameText.text("roguelite.relic.invalid", "Invalid relic selection.")}
	if not get_party_unit_ids().has(uid):
		return {"ok": false, "message": GameText.text("roguelite.relic.invalid_unit", "Unit is not in the current party.")}
	if _get_relic_definition(rid).is_empty():
		return {"ok": false, "message": GameText.text("roguelite.relic.unknown", "Unknown relic.")}

	var state := _get_party_unit_state(uid)
	var equipped := _normalize_string_array(state.get("relic_ids", []))
	if equipped.has(rid):
		return {"ok": true, "message": GameText.text("roguelite.relic.equip_success", "Relic equipped.")}
	if equipped.size() >= 3:
		return {"ok": false, "message": GameText.text("roguelite.relic.slot_full", "This unit already carries 3 relics.")}

	var detached_from_other := _detach_relic_from_all_units(rid)
	if not detached_from_other and not _remove_relic_from_backpack(rid):
		return {"ok": false, "message": GameText.text("roguelite.relic.not_owned", "Relic is not in your backpack.")}

	equipped.append(rid)
	state["relic_ids"] = equipped
	(_run_state["party_unit_states"] as Dictionary)[uid] = state
	return {"ok": true, "message": GameText.text("roguelite.relic.equip_success", "Relic equipped.")}

func unequip_relic_from_unit(unit_id: String, relic_id: String) -> Dictionary:
	var uid := unit_id.strip_edges().to_lower()
	var rid := relic_id.strip_edges().to_lower()
	if uid == "" or rid == "":
		return {"ok": false, "message": GameText.text("roguelite.relic.invalid", "Invalid relic selection.")}
	var state := _get_party_unit_state(uid)
	var equipped := _normalize_string_array(state.get("relic_ids", []))
	if not equipped.has(rid):
		return {"ok": false, "message": GameText.text("roguelite.relic.not_equipped", "Relic is not equipped on this unit.")}
	equipped.erase(rid)
	state["relic_ids"] = equipped
	(_run_state["party_unit_states"] as Dictionary)[uid] = state
	_add_relic_to_backpack(rid)
	return {"ok": true, "message": GameText.text("roguelite.relic.unequip_success", "Relic moved back to backpack.")}

func grant_missing_relics_for_testing() -> Dictionary:
	_load_mode_data()
	var added := 0
	var catalog: Dictionary = _mode_data.get("relic_catalog", {})
	for raw_id in catalog.keys():
		var relic_id := String(raw_id).strip_edges().to_lower()
		if relic_id == "" or _has_relic_in_party_or_backpack(relic_id):
			continue
		_add_relic_to_backpack(relic_id)
		added += 1
	var message_template := GameText.text("roguelite.relic.test_grant_result", "Added {count} relics to backpack for testing.")
	var message := message_template.format({"count": str(added)})
	return {"ok": true, "added": added, "message": message}

func get_party_summary_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var party_data := get_party_unit_data()
	for unit_id in get_party_unit_ids():
		if not party_data.has(unit_id):
			continue
		var unit_data = party_data[unit_id]
		var skill_names: PackedStringArray = []
		for skill in unit_data.get_effective_skills():
			if skill == null:
				continue
			skill_names.append(String(skill.get_display_name()))
		rows.append({
			"unit_id": unit_id,
			"name": unit_data.get_display_name(),
			"class_name": _class_name_for_unit(unit_data.class_id),
			"stats": {
				"hp": int(unit_data.get_effective_max_hp()),
				"atk": int(unit_data.get_effective_attack()),
				"def": int(unit_data.get_effective_defense()),
				"move": int(unit_data.get_effective_move_range()),
				"spd": int(unit_data.get_effective_speed()),
			},
			"skills": skill_names,
		})
	return rows

func get_recent_summary() -> Dictionary:
	return _recent_summary.duplicate(true)

func clear_recent_summary() -> void:
	_recent_summary.clear()

func get_tower_nodes() -> Array[Dictionary]:
	_ensure_run_graph_has_forward_routes()
	var completed := _completed_lookup()
	var accessible := _accessible_lookup()
	var selected_id := String(_run_state.get("selected_node_id", ""))
	var max_completed_floor := _max_completed_floor(completed)
	var rows: Array[Dictionary] = []
	for raw_node in _get_active_nodes():
		if typeof(raw_node) != TYPE_DICTIONARY:
			continue
		var node: Dictionary = raw_node
		var node_id := String(node.get("id", "")).strip_edges()
		if node_id == String(_mode_data.get("entry_node", "entry")):
			continue
		var floor := int(node.get("floor", 0))
		var node_type := String(node.get("type", "battle"))
		var detail_visible := _is_node_detail_visible(floor, max_completed_floor)
		var title := GameText.text(String(node.get("title_key", "")), node_id)
		var description := GameText.text(String(node.get("desc_key", "")), "")
		if not detail_visible:
			title = _build_obscured_node_title(node)
			description = _build_obscured_node_description(node, node_type)
		elif node_type in ["battle", "elite", "boss"]:
			description = "%s\n\n%s" % [description, _build_node_encounter_intel(node)]
		rows.append({
			"id": node_id,
			"type": node_type,
			"title": title,
			"description": description,
			"x": int(node.get("x", 0)),
			"y": int(node.get("y", 0)),
			"floor": floor,
			"status": _node_status_for_ui(node_id, completed, accessible),
			"selected": node_id == selected_id,
			"detail_visible": detail_visible,
		})
	return rows

func get_tower_edges() -> Array[Dictionary]:
	_ensure_run_graph_has_forward_routes()
	var result: Array[Dictionary] = []
	for raw_node in _get_active_nodes():
		if typeof(raw_node) != TYPE_DICTIONARY:
			continue
		var node: Dictionary = raw_node
		var from_id := String(node.get("id", ""))
		if from_id == String(_mode_data.get("entry_node", "entry")):
			continue
		for raw_next in node.get("next", []):
			result.append({"from": from_id, "to": String(raw_next)})
	for raw_start in _get_active_nodes():
		if typeof(raw_start) != TYPE_DICTIONARY:
			continue
		var start_node: Dictionary = raw_start
		if String(start_node.get("id", "")) != String(_mode_data.get("entry_node", "entry")):
			continue
		for raw_next in start_node.get("next", []):
			result.append({"from": String(start_node.get("id", "entry")), "to": String(raw_next)})
	return result

func select_tower_node(node_id: String) -> void:
	_run_state["selected_node_id"] = node_id.strip_edges()

func get_selected_tower_node() -> Dictionary:
	var selected_id := String(_run_state.get("selected_node_id", "")).strip_edges()
	if selected_id == "":
		return {}
	var node := _find_node(selected_id)
	if node.is_empty():
		return {}
	var completed := _completed_lookup()
	var max_completed_floor := _max_completed_floor(completed)
	var floor := int(node.get("floor", 0))
	var node_type := String(node.get("type", "battle"))
	var detail_visible := _is_node_detail_visible(floor, max_completed_floor)
	var title := GameText.text(String(node.get("title_key", "")), selected_id)
	var description := GameText.text(String(node.get("desc_key", "")), "")
	if not detail_visible:
		title = _build_obscured_node_title(node)
		description = _build_obscured_node_description(node, node_type)
	elif node_type in ["battle", "elite", "boss"]:
		description = "%s\n\n%s" % [description, _build_node_encounter_intel(node)]
	return {
		"id": selected_id,
		"title": title,
		"description": description,
		"type": node_type,
		"floor": floor,
		"detail_visible": detail_visible,
	}

func enter_selected_node() -> Dictionary:
	var selected_id := String(_run_state.get("selected_node_id", "")).strip_edges()
	if selected_id == "":
		return {"ok": false, "message": GameText.text("roguelite.tower.no_selection", "Select a node first.")}
	if not _accessible_lookup().has(selected_id):
		return {"ok": false, "message": GameText.text("roguelite.tower.node_locked", "This route is not available yet.")}
	return _enter_node(selected_id)

func has_pending_draft() -> bool:
	return String(_run_state.get("stage", "")) == "draft" and not (_run_state.get("draft_choices", []) as Array).is_empty()

func get_draft_selection_snapshot() -> Dictionary:
	return {"run_state": _run_state.duplicate(true)}

func restore_draft_selection_snapshot(snapshot: Dictionary) -> Dictionary:
	if typeof(snapshot.get("run_state", {})) != TYPE_DICTIONARY:
		return {"ok": false, "message": GameText.text("roguelite.draft.reset_failed", "Failed to reset draft selections.")}
	_run_state = (snapshot.get("run_state", {}) as Dictionary).duplicate(true)
	_runtime_unit_catalog.clear()
	return {"ok": true, "message": GameText.text("roguelite.draft.reset_done", "Draft selections were reset.")}

func finalize_draft_after_confirm() -> Dictionary:
	if String(_run_state.get("stage", "")) != "draft":
		return {"ok": false, "message": GameText.text("roguelite.draft.not_in_stage", "Draft stage is not active.")}
	_run_state["draft_choices"] = []
	_run_state["draft_picks_remaining"] = 0
	_run_state["stage"] = "tower"
	_run_state["selected_node_id"] = ""
	return {"ok": true}

func get_draft_picks_remaining() -> int:
	return int(_run_state.get("draft_picks_remaining", 0))

func get_draft_choices() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for raw_choice in _run_state.get("draft_choices", []):
		if typeof(raw_choice) != TYPE_DICTIONARY:
			continue
		var choice: Dictionary = raw_choice
		var effect: Dictionary = choice.get("effect", {})
		var effect_type := String(effect.get("type", ""))
		var skill_id := String(effect.get("skill_id", "")).strip_edges().to_lower()
		var description := GameText.text(String(choice.get("desc_key", "")), String(choice.get("desc_fallback", "")))
		rows.append({
			"id": String(choice.get("id", "")),
			"title": GameText.text(String(choice.get("title_key", "")), String(choice.get("title_fallback", String(choice.get("id", ""))))),
			"description": description,
			"category": String(choice.get("category", "growth")),
			"effect_type": effect_type,
			"target_unit_id": _resolve_effect_target_unit(effect),
			"target_class_id": String(effect.get("target_class_id", "")).strip_edges().to_lower(),
			"skill_id": skill_id,
			"skill_tags": SkillDataCsvLoader.get_skill_tags(skill_id) if skill_id != "" else [],
			"requires_skill_slot": _effect_requires_skill_slot_assignment(effect),
		})
	return rows

func get_selected_passive_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for passive_id in _normalize_string_array(_run_state.get("team_passive_ids", [])):
		var data := _get_passive_definition(passive_id)
		rows.append({
			"id": passive_id,
			"title": GameText.text(String(data.get("title_key", "")), String(data.get("title", passive_id))),
			"description": GameText.text(String(data.get("desc_key", "")), String(data.get("description", ""))),
			"tags": String(data.get("tags", "")),
		})
	return rows

func get_selected_passive_ids() -> Array[String]:
	return _normalize_string_array(_run_state.get("team_passive_ids", []))

func get_team_passive_slot_count() -> int:
	return TEAM_PASSIVE_SLOT_COUNT

func remove_team_passive(passive_id: String) -> bool:
	var normalized := passive_id.strip_edges().to_lower()
	if normalized == "":
		return false
	var passives := _normalize_string_array(_run_state.get("team_passive_ids", []))
	var index := passives.find(normalized)
	if index < 0:
		return false
	passives.remove_at(index)
	_run_state["team_passive_ids"] = passives
	return true

func get_draft_party_skill_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var party_data := get_party_unit_data()
	for unit_id in get_party_unit_ids():
		if not party_data.has(unit_id):
			continue
		var state := _get_party_unit_state(unit_id)
		var slots := _normalized_bonus_skill_slots(state.get("bonus_skill_ids", []))
		var slot_rows: Array[Dictionary] = []
		for i in range(DRAFT_SKILL_SLOT_COUNT):
			var sid := slots[i]
			slot_rows.append({
				"slot_index": i,
				"skill_id": sid,
				"skill_name": _skill_display_name(sid),
				"class_id": _get_skill_class_id(sid),
			})
		rows.append({
			"unit_id": unit_id,
			"name": party_data[unit_id].get_display_name(),
			"skill_slots": slot_rows,
		})
	return rows

func apply_draft_choice(choice_id: String) -> Dictionary:
	if int(_run_state.get("draft_picks_remaining", 0)) <= 0:
		return {"ok": false, "message": GameText.text("roguelite.draft.selection_locked", "You have already selected all picks. Press Confirm or Reselect.")}
	var normalized := choice_id.strip_edges()
	var choices: Array = _run_state.get("draft_choices", [])
	for i in range(choices.size()):
		if typeof(choices[i]) != TYPE_DICTIONARY:
			continue
		var choice: Dictionary = choices[i]
		if String(choice.get("id", "")) != normalized:
			continue
		if _effect_requires_skill_slot_assignment(choice.get("effect", {})):
			return {
				"ok": false,
				"message": GameText.text("roguelite.draft.drag_required", "Drag this skill card to a unit skill slot."),
			}
		var effect: Dictionary = choice.get("effect", {})
		if String(effect.get("type", "")) == "grant_passive" and get_selected_passive_ids().size() >= TEAM_PASSIVE_SLOT_COUNT:
			return {"ok": false, "message": "Team passive slots are full. Click an equipped passive to replace it."}
		_apply_draft_effect(choice)
		return _consume_applied_draft_choice(i)
	return {"ok": false, "message": GameText.text("roguelite.draft.invalid", "Draft option is no longer available.")}

func apply_draft_choice_to_skill_slot(choice_id: String, unit_id: String, slot_index: int, force_overwrite: bool = false) -> Dictionary:
	if int(_run_state.get("draft_picks_remaining", 0)) <= 0:
		return {"ok": false, "message": GameText.text("roguelite.draft.selection_locked", "You have already selected all picks. Press Confirm or Reselect.")}
	var normalized_choice_id := choice_id.strip_edges()
	var target_unit_id := unit_id.strip_edges().to_lower()
	if target_unit_id == "":
		return {"ok": false, "message": GameText.text("roguelite.draft.invalid_target", "Invalid target unit.")}
	if slot_index < 0 or slot_index >= DRAFT_SKILL_SLOT_COUNT:
		return {"ok": false, "message": GameText.text("roguelite.draft.invalid_slot", "Invalid skill slot.")}

	var choices: Array = _run_state.get("draft_choices", [])
	for i in range(choices.size()):
		if typeof(choices[i]) != TYPE_DICTIONARY:
			continue
		var choice: Dictionary = choices[i]
		if String(choice.get("id", "")) != normalized_choice_id:
			continue

		var effect: Dictionary = choice.get("effect", {})
		if not _effect_requires_skill_slot_assignment(effect):
			return {"ok": false, "message": GameText.text("roguelite.draft.not_skill_card", "This card does not need a skill slot.")}

		var resolved_target := _resolve_effect_target_unit(effect)
		if resolved_target == "" or resolved_target != target_unit_id:
			return {"ok": false, "message": GameText.text("roguelite.draft.target_mismatch", "This card cannot be assigned to that unit.")}

		var state := _get_party_unit_state(target_unit_id)
		var slots := _normalized_bonus_skill_slots(state.get("bonus_skill_ids", []))
		var effect_type := String(effect.get("type", ""))
		var incoming_skill_id := String(effect.get("skill_id", "")).strip_edges().to_lower()
		var base_skill_id := String(effect.get("base_skill_id", "")).strip_edges().to_lower()

		if incoming_skill_id == "":
			return {"ok": false, "message": GameText.text("roguelite.draft.invalid_skill", "Skill data is missing.")}
		if slots.has(incoming_skill_id) or _has_skill_family_owned(slots, incoming_skill_id):
			return {"ok": false, "message": GameText.text("roguelite.draft.skill_owned", "This unit already knows that skill.")}

		if effect_type == "upgrade_skill":
			if base_skill_id == "" or not slots.has(base_skill_id):
				return {"ok": false, "message": GameText.text("roguelite.draft.upgrade_missing_base", "Upgrade prerequisite is missing.")}

		var existing_skill_id := slots[slot_index]
		if existing_skill_id != "" and existing_skill_id != incoming_skill_id and not force_overwrite:
			return {
				"ok": false,
				"requires_overwrite_confirm": true,
				"existing_skill_id": existing_skill_id,
				"existing_skill_name": _skill_display_name(existing_skill_id),
				"incoming_skill_id": incoming_skill_id,
				"incoming_skill_name": _skill_display_name(incoming_skill_id),
				"message": GameText.text("roguelite.draft.overwrite_required", "That slot already has a skill. Overwrite it?"),
			}

		if effect_type == "upgrade_skill" and base_skill_id != "":
			var base_index := slots.find(base_skill_id)
			if base_index >= 0 and base_index != slot_index:
				slots[base_index] = ""

		slots[slot_index] = incoming_skill_id
		state["bonus_skill_ids"] = slots
		(_run_state["party_unit_states"] as Dictionary)[target_unit_id] = state
		return _consume_applied_draft_choice(i)
	return {"ok": false, "message": GameText.text("roguelite.draft.invalid", "Draft option is no longer available.")}

func _consume_applied_draft_choice(choice_index: int) -> Dictionary:
	var choices: Array = _run_state.get("draft_choices", [])
	if choice_index < 0 or choice_index >= choices.size():
		return {"ok": false, "message": GameText.text("roguelite.draft.invalid", "Draft option is no longer available.")}
	choices.remove_at(choice_index)
	_run_state["draft_choices"] = choices
	var remaining := int(_run_state.get("draft_picks_remaining", 1)) - 1
	_run_state["draft_picks_remaining"] = remaining
	if remaining <= 0 or choices.is_empty():
		return {"ok": true, "done": true, "message": GameText.text("roguelite.draft.applied", "Draft option applied.")}
	return {"ok": true, "done": false, "picks_remaining": remaining, "message": GameText.text("roguelite.draft.applied", "Draft option applied.")}

func abandon_to_menu() -> void:
	_run_state = _make_empty_run_state()

func _connect_event_bus() -> void:
	if EventBus == null:
		return
	if not EventBus.unit_died.is_connected(_on_unit_died):
		EventBus.unit_died.connect(_on_unit_died)
	if not EventBus.battle_ended.is_connected(_on_battle_ended):
		EventBus.battle_ended.connect(_on_battle_ended)

func _on_unit_died(unit: Node) -> void:
	if not is_run_active() or String(_run_state.get("stage", "")) != "battle":
		return
	if unit == null or not is_instance_valid(unit):
		return
	if not unit.has_meta("unit_id"):
		return
	if unit.get("data") == null or int(unit.data.team) != 0:
		return
	var unit_id := String(unit.get_meta("unit_id", "")).strip_edges().to_lower()
	if unit_id == "" or _battle_dead_unit_ids.has(unit_id):
		return
	_battle_dead_unit_ids.append(unit_id)

func _on_battle_ended(winner: String) -> void:
	if not is_run_active() or String(_run_state.get("stage", "")) != "battle":
		return
	_resolve_battle_result(winner)

func _resolve_battle_result(winner: String) -> void:
	var current_node_id := String(_run_state.get("current_node_id", "")).strip_edges()
	var current_node := _find_node(current_node_id)
	var casualty_records: Array = _run_state.get("casualty_records", [])
	for unit_id in _battle_dead_unit_ids:
		_record_casualty(unit_id, int(current_node.get("floor", 0)))
		_return_unit_relics_to_backpack(unit_id)
		if EventBus != null and EventBus.has_method("remove_party_unit_id"):
			EventBus.remove_party_unit_id(unit_id)
		(_run_state["party_unit_states"] as Dictionary).erase(unit_id)
	_battle_dead_unit_ids.clear()
	_run_state["casualty_records"] = casualty_records

	if winner != "player":
		_finish_run(false)
		return

	_apply_node_rewards(current_node)
	_mark_node_completed(current_node_id)
	if String(current_node.get("type", "")) == "boss":
		var boss_next := _to_string_array(current_node.get("next", []))
		if boss_next.is_empty():
			# 最終BOSS：結束本輪
			_finish_run(true)
			return
		# 中間BOSS：繼續進入抽選階段
	_generate_draft_choices()
	_run_state["stage"] = "draft"

func _enter_node(node_id: String) -> Dictionary:
	var node := _find_node(node_id)
	if node.is_empty():
		return {"ok": false, "message": GameText.text("roguelite.tower.node_missing", "Node data is missing.")}
	_run_state["current_node_id"] = node_id
	_run_state["selected_node_id"] = node_id
	var node_type := String(node.get("type", "battle"))
	match node_type:
		"battle", "elite", "boss":
			_run_state["stage"] = "battle"
			_battle_dead_unit_ids.clear()
			var payload := _build_battle_payload(node)
			if EventBus != null and EventBus.has_method("set_pending_combat_init_payload"):
				EventBus.set_pending_combat_init_payload(payload)
			return {"ok": true, "scene": BATTLE_SCENE}
		_:
			_apply_node_rewards(node)
			_mark_node_completed(node_id)
			_generate_draft_choices()
			_run_state["stage"] = "draft"
			return {"ok": true, "scene": DRAFT_SCENE}

func _build_battle_payload(node: Dictionary) -> Dictionary:
	var profile: Dictionary = _build_battle_profile_for_node(node)
	var return_scene := DRAFT_SCENE
	var return_button := GameText.text("roguelite.battle.return_draft", "Review Draft")
	if String(node.get("type", "battle")) == "boss":
		var boss_next := _to_string_array(node.get("next", []))
		if boss_next.is_empty():
			# 最終BOSS：戰勝後返回城鎮
			return_scene = TOWN_SCENE
			return_button = GameText.text("roguelite.battle.return_town", "Return to Town")
	var payload := {
		"cache_size": profile.get("map_size", [13, 13]),
		"enemy_unit_ids": profile.get("enemy_unit_ids", []),
		"player_unit_ids": get_party_unit_ids(),
		"player_unit_states": (_run_state.get("party_unit_states", {}) as Dictionary).duplicate(true),
		"runtime_unit_data": _collect_runtime_party_payload(),
		"battle_return_scene": return_scene,
		"battle_return_button": return_button,
		"battle_defeat_return_scene": TOWN_SCENE,
		"battle_defeat_button": GameText.text("roguelite.battle.return_town", "Return to Town"),
		"debug_force_result_buttons": OS.is_debug_build(),
		"note": GameText.text(String(profile.get("note_key", "")), ""),
	}
	var random_map_payload := _build_random_map_payload(node, profile)
	for key in random_map_payload.keys():
		payload[key] = random_map_payload[key]
	return payload

func _build_random_map_payload(node: Dictionary, profile: Dictionary) -> Dictionary:
	var rule := _resolve_battle_difficulty_rule(node, profile)
	if rule.is_empty():
		return {}
	var gen = RandomMapGeneratorScript.new()
	gen.hex_mode = true
	_apply_battle_difficulty_to_generator(gen, rule)
	_configure_roguelite_map_terrain(gen, node, profile)
	gen.player_unit_ids = get_party_unit_ids()
	gen.enemy_unit_ids = _to_string_array(profile.get("enemy_unit_ids", []))
	var config = gen.generate()
	if config == null:
		return {}
	var map_rad: int = config.map_radius if config.map_radius > 0 else maxi(gen.map_width, gen.map_height) / 2
	return {
		"hex_mode": true,
		"map_radius": map_rad,
		"area_tile_cache": _serialize_level_tiles(config),
		"player_spawn_cache": _serialize_level_spawns(config.player_spawns),
		"enemy_spawn_cache": _serialize_level_spawns(config.enemy_spawns),
		"roguelite_battle_difficulty": String(rule.get("difficulty_id", "")),
	}

func _resolve_battle_difficulty_rule(node: Dictionary, profile: Dictionary) -> Dictionary:
	_load_battle_difficulty_rows()
	if _battle_difficulty_rows.is_empty():
		return {}
	var node_type := String(node.get("type", "battle")).strip_edges().to_lower()
	var floor := int(node.get("floor", 0))
	var difficulty_id := String(profile.get("difficulty_id", node.get("difficulty_id", ""))).strip_edges().to_lower()

	if difficulty_id != "":
		for row in _battle_difficulty_rows:
			if String(row.get("difficulty_id", "")) != difficulty_id:
				continue
			if _battle_difficulty_row_matches(row, node_type, floor):
				return row

	for row in _battle_difficulty_rows:
		if _battle_difficulty_row_matches(row, node_type, floor):
			return row
	return {}

func _battle_difficulty_row_matches(row: Dictionary, node_type: String, floor: int) -> bool:
	var row_node_type := String(row.get("node_type", "")).strip_edges().to_lower()
	if row_node_type != "" and row_node_type != "*" and row_node_type != node_type:
		return false
	var min_floor := int(row.get("min_floor", -1))
	var max_floor := int(row.get("max_floor", -1))
	if min_floor >= 0 and floor < min_floor:
		return false
	if max_floor >= 0 and floor > max_floor:
		return false
	return true

func _apply_battle_difficulty_to_generator(gen, rule: Dictionary) -> void:
	gen.map_width = maxi(8, int(rule.get("map_width", 13)))
	gen.map_height = maxi(8, int(rule.get("map_height", 13)))
	gen.max_elevation = clampi(int(rule.get("max_elevation", 2)), 0, 4)
	gen.hill_density = clampf(float(rule.get("hill_density", 1.0)), 0.0, 2.5)
	gen.hill_dispersion = clampf(float(rule.get("hill_dispersion", 0.5)), 0.0, 1.0)
	gen.allow_obstacles = bool(rule.get("allow_obstacles", true))
	gen.obstacle_density = clampf(float(rule.get("obstacle_density", 0.12)), 0.0, 0.95)
	gen.ramp_density = clampf(float(rule.get("ramp_density", 0.5)), 0.0, 1.0)
	gen.surface_coverage = clampf(float(rule.get("surface_coverage", 0.25)), 0.0, 0.95)
	gen.cluster_strength = clampf(float(rule.get("cluster_strength", 0.5)), 0.0, 1.0)
	gen.attack_direction = clampi(int(rule.get("attack_direction", RandomMapGeneratorScript.ATTACK_DIR_S_N)), 0, RandomMapGeneratorScript.ATTACK_DIR_RANDOM)
	gen.allowed_surfaces = _to_string_array(rule.get("allowed_surfaces", []))

## Tower maps present one terrain problem at a time: the base terrain is themed
## for the current segment, and any random surface is one connected material.
func _configure_roguelite_map_terrain(gen, node: Dictionary, profile: Dictionary = {}) -> void:
	var theme_id := String(node.get("theme_id", "")).strip_edges().to_lower()
	match theme_id:
		"sunken_marsh":
			gen.terrain_theme = "swamp"
		"ashen_siege", "ember_procession":
			gen.terrain_theme = "sand"
		"ruin_reclaimer":
			gen.terrain_theme = "brush"
		_:
			gen.terrain_theme = "plains"

	# An encounter declares one guaranteed battlefield question.  This replaces
	# the previous random pick from several unrelated surface materials.
	var primary_surface := String(profile.get("primary_surface", "")).strip_edges()
	if not primary_surface.is_empty():
		var guaranteed_surfaces: Array[String] = [primary_surface]
		gen.allowed_surfaces = guaranteed_surfaces
	gen.cluster_strength = maxf(gen.cluster_strength, 0.82)
	var contract := String(profile.get("terrain_contract", "")).strip_edges().to_lower()
	match contract:
		"water_network":
			gen.surface_coverage = maxf(gen.surface_coverage, 0.32)
			gen.cluster_strength = maxf(gen.cluster_strength, 0.95)
		"electrified_grid":
			gen.surface_coverage = maxf(gen.surface_coverage, 0.28)
			gen.cluster_strength = maxf(gen.cluster_strength, 0.9)
		"fire_lane":
			gen.surface_coverage = maxf(gen.surface_coverage, 0.25)
			gen.cluster_strength = maxf(gen.cluster_strength, 0.86)
		"frostbreak":
			gen.surface_coverage = maxf(gen.surface_coverage, 0.24)
			gen.cluster_strength = maxf(gen.cluster_strength, 0.84)
			gen.max_elevation = maxi(gen.max_elevation, 3)
		"mud_grove", "graveyard":
			gen.surface_coverage = maxf(gen.surface_coverage, 0.27)
			gen.cluster_strength = maxf(gen.cluster_strength, 0.88)
		"high_ground":
			gen.max_elevation = maxi(gen.max_elevation, 3)
		"edge_execution":
			gen.max_elevation = maxi(gen.max_elevation, 3)
			gen.cliffiness = maxf(gen.cliffiness, 0.7)
		"choke_hold":
			gen.allow_obstacles = true
			gen.obstacle_density = maxf(gen.obstacle_density, 0.12)

func _serialize_level_tiles(level_config) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if level_config == null:
		return out
	for raw_tile in level_config.tiles:
		if raw_tile == null:
			continue
		var tile = raw_tile
		var tile_type := "normal"
		if int(tile.tile_type) == 1:
			tile_type = "obstacle"
		elif int(tile.tile_type) == 2:
			tile_type = "ramp"
		var dir: Vector2i = tile.ramp_uphill_dir if tile_type == "ramp" else Vector2i(1, 0)
		out.append({
			"cell": [int(tile.cell.x), int(tile.cell.y)],
			"height": int(tile.height),
			"surface_id": String(tile.surface_id),
			"terrain_variant": String(tile.terrain_variant),
			"tile_type": tile_type,
			"ramp_uphill_dir": [int(dir.x), int(dir.y)],
		})
	return out

func _serialize_level_spawns(raw_spawns: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if typeof(raw_spawns) != TYPE_ARRAY:
		return out
	for raw_spawn in raw_spawns:
		if raw_spawn == null:
			continue
		var spawn = raw_spawn
		var unit_id := String(spawn.unit_id).strip_edges()
		if unit_id == "":
			continue
		out.append({
			"unit_id": unit_id,
			"cell": [int(spawn.cell.x), int(spawn.cell.y)],
		})
	return out

func _to_string_array(raw: Variant) -> Array[String]:
	var result: Array[String] = []
	if typeof(raw) != TYPE_ARRAY:
		return result
	for value in raw:
		var text := String(value).strip_edges()
		if text != "":
			result.append(text)
	return result

func _load_battle_difficulty_rows() -> void:
	if not _battle_difficulty_rows.is_empty():
		return
	var resource: Resource = load(BATTLE_DIFFICULTY_CONFIG_PATH)
	if resource == null:
		push_warning("RogueliteRun: failed to load %s" % BATTLE_DIFFICULTY_CONFIG_PATH)
		return
	if not (resource is RogueliteBattleDifficultyConfig):
		push_warning("RogueliteRun: invalid battle difficulty resource type: %s" % BATTLE_DIFFICULTY_CONFIG_PATH)
		return
	var config: RogueliteBattleDifficultyConfig = resource as RogueliteBattleDifficultyConfig
	for raw_rule in config.rules:
		if raw_rule == null:
			continue
		if not (raw_rule is RogueliteBattleDifficultyRule):
			continue
		var rule: RogueliteBattleDifficultyRule = raw_rule as RogueliteBattleDifficultyRule
		var id := String(rule.difficulty_id).strip_edges().to_lower()
		if id == "":
			continue
		var parsed: Dictionary = {
			"difficulty_id": id,
			"node_type": String(rule.node_type).strip_edges().to_lower(),
			"min_floor": int(rule.min_floor),
			"max_floor": int(rule.max_floor),
			"map_width": int(rule.map_width),
			"map_height": int(rule.map_height),
			"max_elevation": int(rule.max_elevation),
			"hill_density": float(rule.hill_density),
			"allow_obstacles": bool(rule.allow_obstacles),
			"obstacle_density": float(rule.obstacle_density),
			"ramp_density": float(rule.ramp_density),
			"surface_coverage": float(rule.surface_coverage),
			"cluster_strength": float(rule.cluster_strength),
			"attack_direction": int(rule.attack_direction),
			"allowed_surfaces": rule.allowed_surfaces.duplicate(),
		}
		_battle_difficulty_rows.append(parsed)

func _build_battle_profile_for_node(node: Dictionary) -> Dictionary:
	var profile_id := String(node.get("battle_profile_id", "")).strip_edges()
	var profiles: Dictionary = _mode_data.get("battle_profiles", {})
	if profile_id != "" and profiles.has(profile_id):
		return (profiles[profile_id] as Dictionary).duplicate(true)
	return {
		"map_size": [13, 13],
		"enemy_unit_ids": ["enemy_warrior", "enemy_archer_fast", "enemy_archer_scout"],
	}

func _generate_draft_choices() -> void:
	var pool: Array[Dictionary] = []
	var unselected_starting_entries := _build_unselected_starting_skill_draft_entries()
	var unselected_starting_skill_ids: Dictionary = {}
	for entry in unselected_starting_entries:
		var effect: Dictionary = entry.get("effect", {})
		unselected_starting_skill_ids[String(effect.get("skill_id", "")).strip_edges().to_lower()] = true
	for raw_entry in _mode_data.get("draft_entries", []):
		if typeof(raw_entry) != TYPE_DICTIONARY:
			continue
		var entry: Dictionary = (raw_entry as Dictionary).duplicate(true)
		var effect: Dictionary = entry.get("effect", {})
		var skill_id := String(effect.get("skill_id", "")).strip_edges().to_lower()
		# 起始候選由目前隊伍狀態動態建立，避免既有 CSV 條目重複加權。
		if String(effect.get("type", "")) == "grant_skill" and unselected_starting_skill_ids.has(skill_id):
			continue
		pool.append(entry)
	for entry in unselected_starting_entries:
		pool.append(entry)
	for passive_entry in _build_passive_draft_entries():
		pool.append(passive_entry)

	var eligible: Array[Dictionary] = []
	for entry in pool:
		var category := String(entry.get("category", "")).strip_edges().to_lower()
		if category == "growth" or category == "relic":
			continue
		var effect_type := String((entry.get("effect", {}) as Dictionary).get("type", "")).strip_edges().to_lower()
		if effect_type not in ["grant_skill", "upgrade_skill", "grant_passive"]:
			continue
		if not _entry_is_available_at_current_floor(entry):
			continue
		if not _entry_is_eligible(entry):
			continue
		eligible.append(entry)

	var picks: Array[Dictionary] = []
	while picks.size() < 5 and not eligible.is_empty():
		var idx := _rng.randi_range(0, eligible.size() - 1)
		picks.append((eligible[idx] as Dictionary).duplicate(true))
		eligible.remove_at(idx)

	_run_state["draft_choices"] = picks
	_run_state["draft_picks_remaining"] = mini(2, picks.size())

func _build_unselected_starting_skill_draft_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for unit_id in get_party_unit_ids():
		var owned_slots := get_party_skill_slots(unit_id)
		for raw_skill_id in get_starting_skill_candidates(unit_id):
			var skill_id := String(raw_skill_id).strip_edges().to_lower()
			if skill_id == "" or owned_slots.has(skill_id):
				continue
			var skill = SkillDataCsvLoader.load_skill(skill_id)
			if skill == null:
				continue
			entries.append({
				"id": "starting_skill_%s_%s" % [unit_id, skill_id],
				"category": "skill",
				"title_key": String(skill.skill_name_key),
				"desc_key": String(skill.description_key),
				"title_fallback": String(skill.get_display_name()),
				"desc_fallback": String(skill.get_display_description()),
				"effect": {
					"type": "grant_skill",
					"target_unit_ids": [unit_id],
					"skill_id": skill_id,
				},
			})
	return entries

func _entry_is_available_at_current_floor(entry: Dictionary) -> bool:
	var effect: Dictionary = entry.get("effect", {})
	if String(effect.get("type", "")).strip_edges().to_lower() != "grant_skill":
		return true
	var skill_id := String(effect.get("skill_id", "")).strip_edges().to_lower()
	var required_floor := int(entry.get("min_floor", DRAFT_SKILL_MIN_FLOOR.get(skill_id, 1)))
	return _get_current_draft_floor() >= required_floor

func _get_current_draft_floor() -> int:
	var current_node_id := String(_run_state.get("current_node_id", "")).strip_edges()
	var current_node := _find_node(current_node_id)
	if not current_node.is_empty():
		return maxi(1, int(current_node.get("floor", 1)))
	return maxi(1, int(_run_state.get("cleared_floors", 1)))

func _ensure_min_draft_class_variety(picks: Array[Dictionary], pool: Array, used_ids: Array[String]) -> Array[Dictionary]:
	var party_class_ids := _get_active_party_class_ids()
	var required_variety := mini(MIN_DRAFT_CLASS_VARIETY, party_class_ids.size())
	if required_variety <= 1:
		return picks

	var covered_class_ids := _collect_draft_choice_class_ids(picks)
	if covered_class_ids.size() >= required_variety:
		return picks

	for class_id in party_class_ids:
		if covered_class_ids.size() >= required_variety:
			break
		if covered_class_ids.has(class_id):
			continue

		var candidates: Array[Dictionary] = []
		for raw_entry in pool:
			if typeof(raw_entry) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw_entry
			if String(entry.get("category", "")) == "relic":
				continue
			if used_ids.has(String(entry.get("id", ""))):
				continue
			if not _entry_is_available_at_current_floor(entry):
				continue
			if not _entry_is_eligible(entry):
				continue
			var target_unit_id := _resolve_effect_target_unit(entry.get("effect", {}))
			if _class_id_for_party_unit(target_unit_id) != class_id:
				continue
			candidates.append(entry)
		if candidates.is_empty():
			continue

		var chosen := (candidates[_rng.randi_range(0, candidates.size() - 1)] as Dictionary).duplicate(true)
		if picks.size() >= 5:
			var replace_index := picks.size() - 1
			var removed_id := String((picks[replace_index] as Dictionary).get("id", ""))
			if removed_id != "":
				used_ids.erase(removed_id)
			picks[replace_index] = chosen
		else:
			picks.append(chosen)
		used_ids.append(String(chosen.get("id", "")))
		covered_class_ids = _collect_draft_choice_class_ids(picks)

	return picks

func _get_active_party_class_ids() -> Array[String]:
	var class_ids: Array[String] = []
	var party_data := get_party_unit_data()
	for unit_id in get_party_unit_ids():
		if not party_data.has(unit_id):
			continue
		var class_id := String(party_data[unit_id].class_id).strip_edges().to_lower()
		if class_id != "" and not class_ids.has(class_id):
			class_ids.append(class_id)
	return class_ids

func _collect_draft_choice_class_ids(picks: Array[Dictionary]) -> Array[String]:
	var class_ids: Array[String] = []
	for choice in picks:
		var target_unit_id := _resolve_effect_target_unit(choice.get("effect", {}))
		var class_id := _class_id_for_party_unit(target_unit_id)
		if class_id != "" and not class_ids.has(class_id):
			class_ids.append(class_id)
	return class_ids

func _class_id_for_party_unit(unit_id: String) -> String:
	var uid := unit_id.strip_edges().to_lower()
	if uid == "":
		return ""
	var party_data := get_party_unit_data()
	if not party_data.has(uid):
		return ""
	return String(party_data[uid].class_id).strip_edges().to_lower()

func _entry_is_eligible(entry: Dictionary) -> bool:
	var effect: Dictionary = entry.get("effect", {})
	var effect_type := String(effect.get("type", ""))
	if effect_type == "grant_skill":
		var skill_id := String(effect.get("skill_id", "")).strip_edges().to_lower()
		var unit_id := _resolve_effect_target_unit(effect)
		if unit_id == "":
			return false
		var state := _get_party_unit_state(unit_id)
		var bonus_skill_ids := _normalized_bonus_skill_slots(state.get("bonus_skill_ids", []))
		if bonus_skill_ids.has(skill_id):
			return false
		# Treat lv1/lv2/lv3 variants as the same family to avoid resurfacing old base cards.
		if _has_skill_family_owned(bonus_skill_ids, skill_id):
			return false
	if effect_type == "upgrade_skill":
		var base_skill_id := String(effect.get("base_skill_id", "")).strip_edges().to_lower()
		var new_skill_id := String(effect.get("skill_id", "")).strip_edges().to_lower()
		if base_skill_id == "" or new_skill_id == "":
			return false
		var unit_id := _resolve_effect_target_unit(effect)
		if unit_id == "":
			return false
		var state := _get_party_unit_state(unit_id)
		var bonus_skill_ids := _normalized_bonus_skill_slots(state.get("bonus_skill_ids", []))
		# eligible only if the unit owns the prerequisite skill
		if not bonus_skill_ids.has(base_skill_id):
			return false
		# not eligible if the unit already has the upgraded skill
		if bonus_skill_ids.has(new_skill_id):
			return false
	if effect_type == "grant_relic":
		var relic_id := String(effect.get("relic_id", "")).strip_edges().to_lower()
		if relic_id == "" or _get_relic_definition(relic_id).is_empty():
			return false
		return not _has_relic_in_party_or_backpack(relic_id)
	if effect_type == "grant_passive":
		var passive_id := String(effect.get("passive_id", "")).strip_edges().to_lower()
		if passive_id == "" or _get_passive_definition(passive_id).is_empty():
			return false
		return not _normalize_string_array(_run_state.get("team_passive_ids", [])).has(passive_id)
	return _resolve_effect_target_unit(effect) != "" or effect_type in ["grant_relic", "supplies"]

func _apply_draft_effect(choice: Dictionary) -> void:
	var effect: Dictionary = choice.get("effect", {})
	var effect_type := String(effect.get("type", ""))
	match effect_type:
		"stat_bonus":
			var unit_id := _resolve_effect_target_unit(effect)
			if unit_id != "":
				_merge_stat_bonus(unit_id, effect.get("stats", {}))
		"grant_skill":
			var skill_target := _resolve_effect_target_unit(effect)
			var skill_id := String(effect.get("skill_id", "")).strip_edges().to_lower()
			if skill_target != "" and skill_id != "":
				var state: Dictionary = _get_party_unit_state(skill_target)
				var skills := _normalized_bonus_skill_slots(state.get("bonus_skill_ids", []))
				if not skills.has(skill_id) and not _has_skill_family_owned(skills, skill_id):
					var empty_index := skills.find("")
					if empty_index >= 0:
						skills[empty_index] = skill_id
					else:
						skills[0] = skill_id
					state["bonus_skill_ids"] = skills
					(_run_state["party_unit_states"] as Dictionary)[skill_target] = state
		"upgrade_skill":
			var skill_target := _resolve_effect_target_unit(effect)
			var base_skill_id := String(effect.get("base_skill_id", "")).strip_edges().to_lower()
			var new_skill_id := String(effect.get("skill_id", "")).strip_edges().to_lower()
			if skill_target != "" and base_skill_id != "" and new_skill_id != "":
				var state: Dictionary = _get_party_unit_state(skill_target)
				var skills := _normalized_bonus_skill_slots(state.get("bonus_skill_ids", []))
				# replace the base skill with the upgraded version
				var base_idx := skills.find(base_skill_id)
				if base_idx >= 0:
					skills[base_idx] = new_skill_id
				elif not skills.has(new_skill_id):
					var empty_idx := skills.find("")
					if empty_idx >= 0:
						skills[empty_idx] = new_skill_id
				state["bonus_skill_ids"] = skills
				(_run_state["party_unit_states"] as Dictionary)[skill_target] = state
		"grant_relic":
			var relic_id := String(effect.get("relic_id", "")).strip_edges().to_lower()
			_add_relic_to_backpack(relic_id)
		"grant_passive":
			var passive_id := String(effect.get("passive_id", "")).strip_edges().to_lower()
			if passive_id != "":
				var team_passives := _normalize_string_array(_run_state.get("team_passive_ids", []))
				if not team_passives.has(passive_id):
					team_passives.append(passive_id)
					_run_state["team_passive_ids"] = team_passives
		"supplies":
			_run_state["supplies"] = int(_run_state.get("supplies", 0)) + int(effect.get("amount", 0))

func _resolve_effect_target_unit(effect: Dictionary) -> String:
	var preferred_ids: Array = effect.get("target_unit_ids", [])
	if not preferred_ids.is_empty():
		for raw_id in preferred_ids:
			var unit_id := String(raw_id).strip_edges().to_lower()
			if get_party_unit_ids().has(unit_id):
				return unit_id
		return ""
	var target_class := String(effect.get("target_class_id", "")).strip_edges().to_lower()
	if target_class != "":
		var party_data := get_party_unit_data()
		for unit_id in get_party_unit_ids():
			if party_data.has(unit_id) and String(party_data[unit_id].class_id).strip_edges().to_lower() == target_class:
				return unit_id
		return ""
	var party_ids := get_party_unit_ids()
	return party_ids[0] if not party_ids.is_empty() else ""

func _merge_stat_bonus(unit_id: String, raw_stats: Variant) -> void:
	if typeof(raw_stats) != TYPE_DICTIONARY:
		return
	var state := _get_party_unit_state(unit_id)
	var stat_bonus: Dictionary = state.get("stat_bonus", {}).duplicate(true)
	for key in raw_stats.keys():
		var stat_key := String(key)
		stat_bonus[stat_key] = int(stat_bonus.get(stat_key, 0)) + int(raw_stats[key])
	state["stat_bonus"] = stat_bonus
	(_run_state["party_unit_states"] as Dictionary)[unit_id] = state

func _normalize_string_array(raw: Variant) -> Array[String]:
	var out: Array[String] = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for value in raw:
		var text := String(value).strip_edges().to_lower()
		if text != "":
			out.append(text)
	return out

func _skill_family_id(skill_id: String) -> String:
	var sid := skill_id.strip_edges().to_lower()
	if sid == "":
		return ""
	var lv_idx := sid.find("_lv")
	if lv_idx <= 0:
		return sid
	return sid.substr(0, lv_idx)

func _has_skill_family_owned(skill_ids: Array, candidate_skill_id: String) -> bool:
	var candidate_family := _skill_family_id(candidate_skill_id)
	if candidate_family == "":
		return false
	for raw_owned in skill_ids:
		var owned_skill_id := String(raw_owned).strip_edges().to_lower()
		if owned_skill_id == "":
			continue
		if _skill_family_id(owned_skill_id) == candidate_family:
			return true
	return false

func _normalized_bonus_skill_slots(raw_slots: Variant) -> Array[String]:
	var slots: Array[String] = []
	if typeof(raw_slots) == TYPE_ARRAY:
		for value in raw_slots:
			if slots.size() >= DRAFT_SKILL_SLOT_COUNT:
				break
			slots.append(String(value).strip_edges().to_lower())
	while slots.size() < DRAFT_SKILL_SLOT_COUNT:
		slots.append("")
	return slots

func _all_skill_slots_empty(slots: Array[String]) -> bool:
	for slot_id in slots:
		if String(slot_id).strip_edges() != "":
			return false
	return true

func _seed_party_initial_skill_slots(party_ids: Array[String]) -> void:
	var states: Dictionary = _run_state.get("party_unit_states", {})
	for raw_unit_id in party_ids:
		var unit_id := String(raw_unit_id).strip_edges().to_lower()
		if unit_id == "":
			continue
		var state := _make_default_unit_state()
		if states.has(unit_id) and typeof(states[unit_id]) == TYPE_DICTIONARY:
			state = (states[unit_id] as Dictionary).duplicate(true)
		state["bonus_skill_ids"] = ["", "", ""]
		states[unit_id] = state
	_run_state["party_unit_states"] = states

func _initial_skill_slots_for_unit(unit_id: String) -> Array[String]:
	var slots: Array[String] = []
	var unit_data = _resolve_unit_data_for_party(unit_id)
	if unit_data == null:
		if _unit_catalog.is_empty():
			_unit_catalog = UnitDataCsvLoader.load_units(UNIT_DATA_CSV)
		if _unit_catalog.has(unit_id):
			unit_data = _unit_catalog[unit_id]
	if unit_data != null:
		for skill in unit_data.skills:
			# A run begins with exactly one chosen base skill.  Further slots are
			# intentionally reserved for the post-floor five-choose-two drafts.
			if slots.size() >= 1:
				break
			var skill_id := _skill_id_from_skill_data(skill)
			if skill_id != "" and not slots.has(skill_id):
				slots.append(skill_id)
	while slots.size() < DRAFT_SKILL_SLOT_COUNT:
		slots.append("")
	return slots

func get_party_skill_slots(unit_id: String) -> Array[String]:
	var state := _get_party_unit_state(unit_id)
	return _normalized_bonus_skill_slots(state.get("bonus_skill_ids", []))

func get_starting_skill_candidates(unit_id: String) -> Array[String]:
	var unit_data = _resolve_unit_data_for_party(unit_id)
	if unit_data == null:
		return []
	var class_id := String(unit_data.class_id).strip_edges().to_lower()
	if STARTING_SKILL_CANDIDATES.has(class_id):
		var configured_candidates: Array[String] = []
		for raw_skill_id in (STARTING_SKILL_CANDIDATES[class_id] as Array):
			configured_candidates.append(String(raw_skill_id))
		return configured_candidates
	var candidates: Array[String] = []
	for skill in unit_data.skills:
		var skill_id := _skill_id_from_skill_data(skill)
		if not skill_id.is_empty() and not candidates.has(skill_id):
			candidates.append(skill_id)
	return candidates

func set_starting_skill(unit_id: String, skill_id: String) -> Dictionary:
	var uid := unit_id.strip_edges().to_lower()
	var sid := skill_id.strip_edges().to_lower()
	if not get_party_unit_ids().has(uid) or not get_starting_skill_candidates(uid).has(sid):
		return {"ok": false, "message": "Invalid starting skill."}
	if SkillDataCsvLoader.load_skill(sid) == null:
		return {"ok": false, "message": "Skill data is missing."}
	var states: Dictionary = _run_state.get("party_unit_states", {})
	var state: Dictionary = (states.get(uid, _make_default_unit_state()) as Dictionary).duplicate(true)
	state["bonus_skill_ids"] = [sid, "", ""]
	states[uid] = state
	_run_state["party_unit_states"] = states
	_runtime_unit_catalog.erase(uid)
	return {"ok": true, "message": "Starting skill selected."}

func _skill_id_from_skill_data(skill) -> String:
	if skill == null:
		return ""
	var name_key := String(skill.skill_name_key).strip_edges().to_lower()
	if name_key.begins_with("skill.") and name_key.ends_with(".name") and name_key.length() > 11:
		return name_key.substr(6, name_key.length() - 11)
	var desc_key := String(skill.description_key).strip_edges().to_lower()
	if desc_key.begins_with("skill.") and desc_key.ends_with(".desc") and desc_key.length() > 11:
		return desc_key.substr(6, desc_key.length() - 11)
	return ""

func _effect_requires_skill_slot_assignment(effect: Dictionary) -> bool:
	var effect_type := String(effect.get("type", ""))
	return effect_type == "grant_skill" or effect_type == "upgrade_skill"

func _skill_display_name(skill_id: String) -> String:
	var sid := skill_id.strip_edges().to_lower()
	if sid == "":
		return GameText.text("roguelite.draft.slot.empty", "Empty")
	var skill = SkillDataCsvLoader.load_skill(sid)
	if skill != null:
		return String(skill.get_display_name())
	return sid

func _get_skill_class_id(skill_id: String) -> String:
	var sid := skill_id.strip_edges().to_lower()
	if sid == "":
		return ""
	var draft_entries: Array = _mode_data.get("draft_entries", [])
	for entry in draft_entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var effect: Dictionary = entry.get("effect", {})
		if String(effect.get("skill_id", "")).strip_edges().to_lower() == sid:
			return String(effect.get("target_class_id", "")).strip_edges().to_lower()
	return ""

func _get_passive_definition(passive_id: String) -> Dictionary:
	var pid := passive_id.strip_edges().to_lower()
	if pid == "":
		return {}
	var catalog: Dictionary = _mode_data.get("passive_catalog", {})
	if catalog.has(pid):
		return (catalog[pid] as Dictionary).duplicate(true)
	return {}

func _build_passive_draft_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var catalog: Dictionary = _mode_data.get("passive_catalog", {})
	for key in catalog.keys():
		var passive_id := String(key).strip_edges().to_lower()
		if passive_id == "":
			continue
		if not _passive_matches_active_loadout(passive_id):
			continue
		var passive: Dictionary = catalog[key] as Dictionary
		entries.append({
			"id": "passive_%s" % passive_id,
			"category": "passive",
			"title_key": String(passive.get("title_key", "")).strip_edges(),
			"desc_key": String(passive.get("desc_key", "")).strip_edges(),
			"title_fallback": String(passive.get("title", passive_id)),
			"desc_fallback": String(passive.get("description", "")),
			"effect": {
				"type": "grant_passive",
				"passive_id": passive_id,
			},
		})
	return entries

func _passive_matches_active_loadout(passive_id: String) -> bool:
	var required_tags: Array = PASSIVE_RELEVANCE_TAGS.get(passive_id, [])
	if required_tags.is_empty():
		return true
	for unit_id in get_party_unit_ids():
		for skill_id in get_party_skill_slots(unit_id):
			if skill_id.is_empty():
				continue
			var skill = SkillDataCsvLoader.load_skill(skill_id)
			if skill == null:
				continue
			var skill_tags := SkillDataCsvLoader.get_skill_tags_from_skill(skill)
			for tag in required_tags:
				if skill_tags.has(tag):
					return true
	return false

func _get_relic_definition(relic_id: String) -> Dictionary:
	var rid := relic_id.strip_edges().to_lower()
	if rid == "":
		return {}
	var catalog: Dictionary = _mode_data.get("relic_catalog", {})
	if catalog.has(rid):
		return (catalog[rid] as Dictionary).duplicate(true)
	return {}

func _add_relic_to_backpack(relic_id: String) -> void:
	var rid := relic_id.strip_edges().to_lower()
	if rid == "" or _get_relic_definition(rid).is_empty():
		return
	var bag := _normalize_string_array(_run_state.get("relic_backpack", []))
	if not bag.has(rid):
		bag.append(rid)
	_run_state["relic_backpack"] = bag

func _remove_relic_from_backpack(relic_id: String) -> bool:
	var rid := relic_id.strip_edges().to_lower()
	var bag := _normalize_string_array(_run_state.get("relic_backpack", []))
	if not bag.has(rid):
		return false
	bag.erase(rid)
	_run_state["relic_backpack"] = bag
	return true

func _detach_relic_from_all_units(relic_id: String) -> bool:
	var rid := relic_id.strip_edges().to_lower()
	if rid == "":
		return false
	var touched := false
	var states: Dictionary = _run_state.get("party_unit_states", {})
	for unit_id in states.keys():
		var state: Dictionary = (states[unit_id] as Dictionary).duplicate(true)
		var equipped := _normalize_string_array(state.get("relic_ids", []))
		if not equipped.has(rid):
			continue
		equipped.erase(rid)
		state["relic_ids"] = equipped
		states[String(unit_id)] = state
		touched = true
	_run_state["party_unit_states"] = states
	return touched

func _has_relic_in_party_or_backpack(relic_id: String) -> bool:
	var rid := relic_id.strip_edges().to_lower()
	if rid == "":
		return false
	if _normalize_string_array(_run_state.get("relic_backpack", [])).has(rid):
		return true
	for raw_state in (_run_state.get("party_unit_states", {}) as Dictionary).values():
		if typeof(raw_state) != TYPE_DICTIONARY:
			continue
		if _normalize_string_array((raw_state as Dictionary).get("relic_ids", [])).has(rid):
			return true
	return false

func _return_unit_relics_to_backpack(unit_id: String) -> void:
	var uid := unit_id.strip_edges().to_lower()
	if uid == "":
		return
	var state := _get_party_unit_state(uid)
	for relic_id in _normalize_string_array(state.get("relic_ids", [])):
		_add_relic_to_backpack(relic_id)

func _mark_node_completed(node_id: String) -> void:
	var completed: Array = _run_state.get("completed_node_ids", [])
	if not completed.has(node_id):
		completed.append(node_id)
	_run_state["completed_node_ids"] = completed
	_run_state["cleared_floors"] = maxi(int(_run_state.get("cleared_floors", 0)), int(_find_node(node_id).get("floor", 0)))
	_rebuild_accessible_nodes()

func _apply_node_rewards(node: Dictionary) -> void:
	var rewards: Dictionary = node.get("rewards", {})
	_run_state["supplies"] = int(_run_state.get("supplies", 0)) + int(rewards.get("supplies", 0))

func _finish_run(victory: bool) -> void:
	var casualties: Array = []
	for raw_record in _run_state.get("casualty_records", []):
		if typeof(raw_record) == TYPE_DICTIONARY:
			casualties.append((raw_record as Dictionary).duplicate(true))
	_recent_summary = {
		"victory": victory,
		"cleared_floors": int(_run_state.get("cleared_floors", 0)),
		"supplies": int(_run_state.get("supplies", 0)),
		"casualties": casualties,
	}
	_run_state["active"] = false
	_run_state["stage"] = "ended"
	_run_state["draft_choices"] = []
	_run_state["draft_picks_remaining"] = 0
	_run_state["selected_node_id"] = ""
	_run_state["current_node_id"] = ""
	if not victory:
		_persistent_state["pending_hero_class_reroll"] = true

func _record_casualty(unit_id: String, floor: int) -> void:
	for raw_record in _run_state.get("casualty_records", []):
		if typeof(raw_record) != TYPE_DICTIONARY:
			continue
		var existing: Dictionary = raw_record
		if String(existing.get("unit_id", "")) == unit_id and int(existing.get("floor", -1)) == floor:
			return
	(_run_state["casualty_records"] as Array).append({"unit_id": unit_id, "floor": floor})

func _refresh_recruit_candidates() -> void:
	_run_state["recruit_candidates"] = []

func _apply_pending_hero_class_reroll(party_ids: Array[String]) -> void:
	if party_ids.is_empty():
		return
	if _unit_catalog.is_empty():
		_unit_catalog = UnitDataCsvLoader.load_units(UNIT_DATA_CSV)
	var runtime_units: Dictionary = _run_state.get("runtime_units", {})
	for raw_unit_id in party_ids:
		var unit_id := String(raw_unit_id).strip_edges().to_lower()
		if unit_id == "":
			continue
		var class_id := _pick_random_hero_class_id()
		var profile := _get_recruit_profile(class_id)
		var display_name := _display_name_for_unit(unit_id)
		var unit_data = _build_runtime_recruit_unit(unit_id, display_name, class_id, profile)
		if _unit_catalog.has(unit_id):
			var base_unit = _unit_catalog[unit_id]
			unit_data.unit_name_key = String(base_unit.unit_name_key)
		runtime_units[unit_id] = _serialize_runtime_unit_data(unit_data)
		_runtime_unit_catalog.erase(unit_id)
	_run_state["runtime_units"] = runtime_units

func _pick_random_hero_class_id() -> String:
	var unlocked := get_unlocked_hero_class_ids()
	if unlocked.is_empty():
		return "warrior"
	return unlocked[_rng.randi_range(0, unlocked.size() - 1)]

func _generate_random_recruit_candidate(source_unit_id: String = "") -> Dictionary:
	var profile_id := _pick_recruit_profile_id(source_unit_id)
	var profile: Dictionary = _get_recruit_profile(profile_id)
	var generated_name := _generate_recruit_name()
	var unit_id := "rr_%d_%04d" % [Time.get_unix_time_from_system(), _rng.randi_range(1000, 9999)]
	var unit_data: UnitDataClass = _build_runtime_recruit_unit(unit_id, generated_name, profile_id, profile)
	var skill_names: Array[String] = []
	for skill in unit_data.skills:
		if skill != null:
			skill_names.append(String(skill.get_display_name()))
	var background := _generate_recruit_background()
	var cost := _calculate_recruit_cost(unit_data, skill_names.size())
	return {
		"unit_id": unit_id,
		"name": generated_name,
		"class_id": profile_id,
		"class_name": _class_name_for_unit(profile_id),
		"description": background,
		"background": background,
		"cost": cost,
		"skill_names": skill_names,
		"attributes": {
			"str": int(unit_data.str_stat),
			"dex": int(unit_data.dex_stat),
			"con": int(unit_data.con_stat),
			"int": int(unit_data.int_stat),
			"wis": int(unit_data.wis_stat),
			"cha": int(unit_data.cha_stat),
		},
		"runtime_unit_data": _serialize_runtime_unit_data(unit_data),
	}

func _candidate_cost(unit_id: String) -> int:
	for raw_candidate in _run_state.get("recruit_candidates", []):
		if typeof(raw_candidate) != TYPE_DICTIONARY:
			continue
		var candidate: Dictionary = raw_candidate
		if String(candidate.get("unit_id", "")) == unit_id:
			return int(candidate.get("cost", 18))
	return 18

func _rebuild_accessible_nodes() -> void:
	var completed := _completed_lookup()
	var max_floor := 0
	for raw_node in _get_active_nodes():
		if typeof(raw_node) != TYPE_DICTIONARY:
			continue
		var node: Dictionary = raw_node
		var node_id := String(node.get("id", ""))
		if completed.has(node_id):
			max_floor = maxi(max_floor, int(node.get("floor", 0)))
	var next_floor := max_floor + 1
	var accessible: Array[String] = []
	for raw_node in _get_active_nodes():
		if typeof(raw_node) != TYPE_DICTIONARY:
			continue
		var node: Dictionary = raw_node
		var node_id := String(node.get("id", ""))
		if node_id == String(_mode_data.get("entry_node", "entry")) or completed.has(node_id):
			continue
		if int(node.get("floor", 0)) != next_floor:
			continue
		if _prerequisites_met(node, completed):
			accessible.append(node_id)
	_run_state["accessible_node_ids"] = accessible

func _prerequisites_met(node: Dictionary, completed: Dictionary) -> bool:
	var prev_nodes: Array = node.get("prev", [])
	if prev_nodes.is_empty():
		return true
	var mode := String(node.get("prerequisite_mode", "any")).strip_edges().to_lower()
	if mode == "all":
		for raw_prev in prev_nodes:
			if not completed.has(String(raw_prev)):
				return false
		return true
	for raw_prev in prev_nodes:
		if completed.has(String(raw_prev)):
			return true
	return false

func _completed_lookup() -> Dictionary:
	var result: Dictionary = {}
	for raw_id in _run_state.get("completed_node_ids", []):
		result[String(raw_id)] = true
	return result

func _accessible_lookup() -> Dictionary:
	var result: Dictionary = {}
	for raw_id in _run_state.get("accessible_node_ids", []):
		result[String(raw_id)] = true
	return result

func _node_status_for_ui(node_id: String, completed: Dictionary, accessible: Dictionary) -> String:
	if completed.has(node_id):
		return "completed"
	if accessible.has(node_id):
		return "available"
	return "locked"

func _max_completed_floor(completed: Dictionary) -> int:
	var max_floor := 0
	for raw_node in _get_active_nodes():
		if typeof(raw_node) != TYPE_DICTIONARY:
			continue
		var node: Dictionary = raw_node
		if not completed.has(String(node.get("id", ""))):
			continue
		max_floor = maxi(max_floor, int(node.get("floor", 0)))
	return max_floor

func _is_node_detail_visible(node_floor: int, max_completed_floor: int) -> bool:
	var current_floor := max_completed_floor + 1
	var next_floor := current_floor + 1
	return node_floor <= next_floor

func _build_obscured_node_title(node: Dictionary) -> String:
	var floor := int(node.get("floor", 0))
	var incoming := (node.get("prev", []) as Array).size()
	var outgoing := (node.get("next", []) as Array).size()
	return "%s%d  %s %d/%d" % [
		GameText.text("roguelite.tower.floor_short", "F"),
		floor,
		GameText.text("roguelite.tower.branch_short", "Branches"),
		incoming,
		outgoing,
	]

func _build_obscured_node_description(node: Dictionary, node_type: String) -> String:
	var incoming := (node.get("prev", []) as Array).size()
	var outgoing := (node.get("next", []) as Array).size()
	return "%s\n%s: %s\n%s: %d  |  %s: %d" % [
		GameText.text("roguelite.tower.obscured_desc", "Only rough intel is available for this floor."),
		GameText.text("roguelite.tower.node_type", "Node Type"),
		GameText.text("roguelite.node.type.%s" % node_type, node_type.capitalize()),
		GameText.text("roguelite.tower.branch_in", "Inbound"),
		incoming,
		GameText.text("roguelite.tower.branch_out", "Outbound"),
		outgoing,
	]

func _build_node_encounter_intel(node: Dictionary) -> String:
	var type_tags := ", ".join(_to_string_array(node.get("enemy_type_tags", [])))
	var threat := String(node.get("threat_summary", "")).strip_edges()
	var surface := String(node.get("primary_surface", "")).strip_edges()
	return "\n".join([
		GameText.text("roguelite.tower.intel_header", "Encounter Intel"),
		GameText.text("roguelite.tower.intel_types", "Enemy types: %s") % (type_tags if not type_tags.is_empty() else "-"),
		GameText.text("roguelite.tower.intel_threat", "Threat: %s") % (threat if not threat.is_empty() else "-"),
		GameText.text("roguelite.tower.intel_surface", "Terrain sign: %s") % (surface if not surface.is_empty() else "-"),
	])

func _find_node(node_id: String) -> Dictionary:
	for raw_node in _get_active_nodes():
		if typeof(raw_node) != TYPE_DICTIONARY:
			continue
		var node: Dictionary = raw_node
		if String(node.get("id", "")) == node_id:
			return node.duplicate(true)
	return {}

func _display_name_for_unit(unit_id: String) -> String:
	var runtime_unit = _resolve_runtime_unit_data(unit_id)
	if runtime_unit != null:
		return runtime_unit.get_display_name()
	if _unit_catalog.is_empty():
		_unit_catalog = UnitDataCsvLoader.load_units(UNIT_DATA_CSV)
	if _unit_catalog.has(unit_id):
		return _unit_catalog[unit_id].get_display_name()
	return unit_id

func _candidate_for_unit_id(unit_id: String) -> Dictionary:
	for raw_candidate in _run_state.get("recruit_candidates", []):
		if typeof(raw_candidate) != TYPE_DICTIONARY:
			continue
		var candidate: Dictionary = raw_candidate
		if String(candidate.get("unit_id", "")) == unit_id:
			return candidate
	return {}

func _resolve_unit_data_for_party(unit_id: String):
	var runtime_unit = _resolve_runtime_unit_data(unit_id)
	if runtime_unit != null:
		return runtime_unit
	if not _unit_catalog.has(unit_id):
		return null
	return _unit_catalog[unit_id]

func _resolve_runtime_unit_data(unit_id: String):
	if _runtime_unit_catalog.has(unit_id):
		return _runtime_unit_catalog[unit_id]
	var runtime_units: Dictionary = _run_state.get("runtime_units", {})
	if not runtime_units.has(unit_id):
		return null
	var raw_data: Variant = runtime_units[unit_id]
	if typeof(raw_data) != TYPE_DICTIONARY:
		return null
	var built = _deserialize_runtime_unit_data(raw_data as Dictionary)
	if built == null:
		return null
	_runtime_unit_catalog[unit_id] = built
	return built

func _collect_runtime_party_payload() -> Dictionary:
	var payload: Dictionary = {}
	for unit_id in get_party_unit_ids():
		var runtime_units: Dictionary = _run_state.get("runtime_units", {})
		if runtime_units.has(unit_id) and typeof(runtime_units[unit_id]) == TYPE_DICTIONARY:
			payload[unit_id] = (runtime_units[unit_id] as Dictionary).duplicate(true)
	return payload

func _random_recruit_config() -> Dictionary:
	if typeof(_mode_data.get("random_recruit_generation", {})) != TYPE_DICTIONARY:
		return {}
	return _mode_data.get("random_recruit_generation", {}) as Dictionary

func _pick_recruit_profile_id(source_unit_id: String = "") -> String:
	var cfg := _random_recruit_config()
	var class_weights: Dictionary = cfg.get("class_weights", {})
	if source_unit_id != "":
		var class_hint := ""
		if _unit_catalog.is_empty():
			_unit_catalog = UnitDataCsvLoader.load_units(UNIT_DATA_CSV)
		if _unit_catalog.has(source_unit_id):
			class_hint = String(_unit_catalog[source_unit_id].class_id).strip_edges().to_lower()
		if class_hint != "" and _rng.randf() <= 0.65:
			return class_hint
	var weighted: Array = []
	for key in class_weights.keys():
		var class_id := String(key).strip_edges().to_lower()
		var weight := maxi(0, int(class_weights[key]))
		if class_id == "" or weight <= 0:
			continue
		for _i in range(weight):
			weighted.append(class_id)
	if weighted.is_empty():
		return "warrior"
	return String(weighted[_rng.randi_range(0, weighted.size() - 1)])

func _get_recruit_profile(profile_id: String) -> Dictionary:
	var cfg := _random_recruit_config()
	var profiles: Dictionary = cfg.get("class_profiles", {})
	if profiles.has(profile_id) and typeof(profiles[profile_id]) == TYPE_DICTIONARY:
		return (profiles[profile_id] as Dictionary).duplicate(true)
	if profiles.has("warrior") and typeof(profiles["warrior"]) == TYPE_DICTIONARY:
		return (profiles["warrior"] as Dictionary).duplicate(true)
	return {}

func _build_runtime_recruit_unit(unit_id: String, unit_name: String, class_id: String, profile: Dictionary):
	var unit_data := UnitDataClass.new()
	unit_data.unit_name = unit_name
	unit_data.unit_name_key = ""
	unit_data.team = 0
	unit_data.class_id = class_id

	var base_stats: Dictionary = profile.get("base_stats", {})
	var variances: Dictionary = profile.get("variance", {})
	unit_data.max_hp = _stat_roll(base_stats, variances, "max_hp", 72)
	unit_data.attack = _stat_roll(base_stats, variances, "attack", 12)
	unit_data.defense = _stat_roll(base_stats, variances, "defense", 3)
	unit_data.move_range = _stat_roll(base_stats, variances, "move_range", 4)
	unit_data.attack_range = _stat_roll(base_stats, variances, "attack_range", 1)
	unit_data.speed = _stat_roll(base_stats, variances, "speed", 10)
	unit_data.jump_height = _stat_roll(base_stats, variances, "jump_height", 2)
	unit_data.max_ap = _stat_roll(base_stats, variances, "max_ap", 6)
	unit_data.ap_per_turn = _stat_roll(base_stats, variances, "ap_per_turn", 4)
	unit_data.move_ap_cost = 1
	unit_data.move_rate = 1
	unit_data.str_stat = _stat_roll(base_stats, variances, "str", 8)
	unit_data.dex_stat = _stat_roll(base_stats, variances, "dex", 8)
	unit_data.con_stat = _stat_roll(base_stats, variances, "con", 8)
	unit_data.int_stat = _stat_roll(base_stats, variances, "int", 8)
	unit_data.wis_stat = _stat_roll(base_stats, variances, "wis", 8)
	unit_data.cha_stat = _stat_roll(base_stats, variances, "cha", 8)

	var skill_pool: Array = profile.get("skill_pool", [])
	var skill_count_range: Array = profile.get("starting_skill_count", [1, 2])
	var min_skills := 1
	var max_skills := 2
	if skill_count_range.size() >= 2:
		min_skills = int(skill_count_range[0])
		max_skills = int(skill_count_range[1])
	var target_skill_count := _rng.randi_range(mini(min_skills, max_skills), maxi(min_skills, max_skills))
	var skill_ids := _pick_unique_strings(skill_pool, target_skill_count)
	for skill_id in skill_ids:
		var skill = SkillDataCsvLoader.load_skill(String(skill_id))
		if skill != null:
			unit_data.skills.append(skill)

	return unit_data

func _stat_roll(base_stats: Dictionary, variances: Dictionary, key: String, fallback: int) -> int:
	var base_value := int(base_stats.get(key, fallback))
	var variance := maxi(0, int(variances.get(key, 0)))
	if variance <= 0:
		return base_value
	return base_value + _rng.randi_range(-variance, variance)

func _pick_unique_strings(source: Array, count: int) -> Array[String]:
	var pool: Array[String] = []
	for raw in source:
		var item := String(raw).strip_edges().to_lower()
		if item != "" and not pool.has(item):
			pool.append(item)
	var picked: Array[String] = []
	while not pool.is_empty() and picked.size() < count:
		var idx := _rng.randi_range(0, pool.size() - 1)
		picked.append(pool[idx])
		pool.remove_at(idx)
	return picked

func _generate_recruit_name() -> String:
	var cfg := _random_recruit_config()
	var first_keys: Array = cfg.get("first_name_keys", [])
	var title_keys: Array = cfg.get("title_keys", [])
	if first_keys.is_empty() or title_keys.is_empty():
		return "Wanderer %d" % _rng.randi_range(10, 99)
	var first_key := String(first_keys[_rng.randi_range(0, first_keys.size() - 1)])
	var title_key := String(title_keys[_rng.randi_range(0, title_keys.size() - 1)])
	var template := GameText.text("roguelite.recruit.name_format", "{first} {title}")
	return template.format({
		"first": GameText.text(first_key, "Recruit"),
		"title": GameText.text(title_key, "Wanderer"),
	})

func _generate_recruit_background() -> String:
	var cfg := _random_recruit_config()
	var openings: Array = cfg.get("background_opening_keys", [])
	var motives: Array = cfg.get("background_motive_keys", [])
	var traits: Array = cfg.get("background_trait_keys", [])
	if openings.is_empty() or motives.is_empty() or traits.is_empty():
		return GameText.text("roguelite.recruit.bg.fallback", "A traveler looking for a place in the expedition.")
	var opening_key := String(openings[_rng.randi_range(0, openings.size() - 1)])
	var motive_key := String(motives[_rng.randi_range(0, motives.size() - 1)])
	var trait_key := String(traits[_rng.randi_range(0, traits.size() - 1)])
	var template := GameText.text("roguelite.recruit.background_format", "{opening} {motive} {trait}")
	return template.format({
		"opening": GameText.text(opening_key, ""),
		"motive": GameText.text(motive_key, ""),
		"trait": GameText.text(trait_key, ""),
	})

func _calculate_recruit_cost(unit_data, skill_count: int) -> int:
	var cfg := _random_recruit_config()
	var pricing: Dictionary = cfg.get("pricing", {})
	var cost := float(pricing.get("base_cost", 10.0))
	cost += float(unit_data.max_hp) * float(pricing.get("per_hp", 0.08))
	cost += float(unit_data.attack) * float(pricing.get("per_attack", 0.9))
	cost += float(unit_data.defense) * float(pricing.get("per_defense", 0.8))
	cost += float(unit_data.speed) * float(pricing.get("per_speed", 0.55))
	cost += float(unit_data.move_range) * float(pricing.get("per_move", 1.1))
	cost += float(unit_data.str_stat + unit_data.dex_stat + unit_data.con_stat + unit_data.int_stat + unit_data.wis_stat + unit_data.cha_stat) * float(pricing.get("per_attribute", 0.14))
	cost += float(skill_count) * float(pricing.get("per_starting_skill", 3.4))
	var min_cost := int(pricing.get("min_cost", 12))
	return maxi(min_cost, int(round(cost)))

func _serialize_runtime_unit_data(unit_data) -> Dictionary:
	var skill_ids: Array[String] = []
	for skill in unit_data.skills:
		if skill != null:
			var resolved_skill_id := _resolve_skill_id_from_data(skill)
			if resolved_skill_id != "":
				skill_ids.append(resolved_skill_id)
	return {
		"unit_name": String(unit_data.unit_name),
		"class_id": String(unit_data.class_id),
		"team": int(unit_data.team),
		"max_hp": int(unit_data.max_hp),
		"attack": int(unit_data.attack),
		"defense": int(unit_data.defense),
		"move_range": int(unit_data.move_range),
		"attack_range": int(unit_data.attack_range),
		"jump_height": int(unit_data.jump_height),
		"max_ap": int(unit_data.max_ap),
		"ap_per_turn": int(unit_data.ap_per_turn),
		"move_ap_cost": int(unit_data.move_ap_cost),
		"move_rate": int(unit_data.move_rate),
		"speed": int(unit_data.speed),
		"str": int(unit_data.str_stat),
		"dex": int(unit_data.dex_stat),
		"con": int(unit_data.con_stat),
		"int": int(unit_data.int_stat),
		"wis": int(unit_data.wis_stat),
		"cha": int(unit_data.cha_stat),
		"skill_ids": skill_ids,
	}

func _resolve_skill_id_from_data(skill) -> String:
	if skill == null:
		return ""
	var target_name_key := String(skill.skill_name_key).strip_edges()
	if target_name_key == "":
		return ""
	for raw_id in SkillDataCsvLoader.SKILL_PATHS.keys():
		var skill_id := String(raw_id).strip_edges().to_lower()
		if skill_id == "":
			continue
		var known_skill = SkillDataCsvLoader.load_skill(skill_id)
		if known_skill == null:
			continue
		if String(known_skill.skill_name_key).strip_edges() == target_name_key:
			return skill_id
	return ""

func _deserialize_runtime_unit_data(raw: Dictionary):
	var unit_data := UnitDataClass.new()
	unit_data.unit_name = String(raw.get("unit_name", "Recruit"))
	unit_data.unit_name_key = ""
	unit_data.class_id = String(raw.get("class_id", ""))
	unit_data.team = int(raw.get("team", 0))
	unit_data.max_hp = int(raw.get("max_hp", 72))
	unit_data.attack = int(raw.get("attack", 12))
	unit_data.defense = int(raw.get("defense", 3))
	unit_data.move_range = int(raw.get("move_range", 4))
	unit_data.attack_range = int(raw.get("attack_range", 1))
	unit_data.jump_height = int(raw.get("jump_height", 2))
	unit_data.max_ap = int(raw.get("max_ap", 6))
	unit_data.ap_per_turn = int(raw.get("ap_per_turn", 4))
	unit_data.move_ap_cost = int(raw.get("move_ap_cost", 1))
	unit_data.move_rate = int(raw.get("move_rate", 1))
	unit_data.speed = int(raw.get("speed", 10))
	unit_data.str_stat = int(raw.get("str", 8))
	unit_data.dex_stat = int(raw.get("dex", 8))
	unit_data.con_stat = int(raw.get("con", 8))
	unit_data.int_stat = int(raw.get("int", 8))
	unit_data.wis_stat = int(raw.get("wis", 8))
	unit_data.cha_stat = int(raw.get("cha", 8))
	var raw_skill_ids: Variant = raw.get("skill_ids", [])
	if typeof(raw_skill_ids) == TYPE_ARRAY:
		for raw_skill_id in raw_skill_ids:
			var skill_id := String(raw_skill_id).strip_edges().to_lower()
			if skill_id == "":
				continue
			var skill = SkillDataCsvLoader.load_skill(skill_id)
			if skill != null:
				unit_data.skills.append(skill)
	return unit_data

func _class_name_for_unit(class_id: String) -> String:
	if class_id == "":
		return GameText.text("roguelite.unit.class_free", "Unassigned")
	return GameText.text("class.%s.name" % class_id, class_id.capitalize())

func _get_party_unit_state(unit_id: String) -> Dictionary:
	var uid := unit_id.strip_edges().to_lower()
	var states: Dictionary = _run_state.get("party_unit_states", {})
	if states.has(uid):
		return (states[uid] as Dictionary).duplicate(true)
	return _make_default_unit_state()

func _apply_state_to_unit_data(unit_data, state: Dictionary) -> void:
	var stat_bonus: Dictionary = state.get("stat_bonus", {})
	_apply_stat_bonus_to_unit_data(unit_data, stat_bonus)
	unit_data.skills.clear()
	for raw_skill_id in _normalized_bonus_skill_slots(state.get("bonus_skill_ids", [])):
		var skill_id := String(raw_skill_id).strip_edges().to_lower()
		if skill_id == "":
			continue
		var skill = SkillDataCsvLoader.load_skill(skill_id)
		if skill != null:
			unit_data.skills.append(skill)

	for relic_id in _normalize_string_array(state.get("relic_ids", [])):
		var relic := _get_relic_definition(relic_id)
		if relic.is_empty():
			continue
		_apply_stat_bonus_to_unit_data(unit_data, relic.get("stat_bonus", {}))
		for skill_id in _normalize_string_array(relic.get("passive_skill_ids", [])):
			_append_skill_to_unit_data(unit_data, skill_id)
		for skill_id in _normalize_string_array(relic.get("active_skill_ids", [])):
			_append_skill_to_unit_data(unit_data, skill_id)

func _apply_stat_bonus_to_unit_data(unit_data, raw_bonus: Variant) -> void:
	if typeof(raw_bonus) != TYPE_DICTIONARY:
		return
	var stat_bonus: Dictionary = raw_bonus
	unit_data.max_hp += int(stat_bonus.get("max_hp", 0))
	unit_data.attack += int(stat_bonus.get("attack", 0))
	unit_data.defense += int(stat_bonus.get("defense", 0))
	unit_data.move_range += int(stat_bonus.get("move_range", 0))
	unit_data.speed += int(stat_bonus.get("speed", 0))
	unit_data.str_stat += int(stat_bonus.get("str", 0))
	unit_data.dex_stat += int(stat_bonus.get("dex", 0))
	unit_data.con_stat += int(stat_bonus.get("con", 0))
	unit_data.int_stat += int(stat_bonus.get("int", 0))
	unit_data.wis_stat += int(stat_bonus.get("wis", 0))
	unit_data.cha_stat += int(stat_bonus.get("cha", 0))

func _append_skill_to_unit_data(unit_data, skill_id: String) -> void:
	var sid := skill_id.strip_edges().to_lower()
	if sid == "":
		return
	var skill = SkillDataCsvLoader.load_skill(sid)
	if skill != null:
		unit_data.skills.append(skill)

func _load_mode_data() -> void:
	if not _mode_data.is_empty():
		return
	var file := FileAccess.open(MODE_DATA_PATH, FileAccess.READ)
	if file == null:
		push_error("RogueliteRun: failed to open %s" % MODE_DATA_PATH)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("RogueliteRun: invalid JSON root in %s" % MODE_DATA_PATH)
		return
	var root: Dictionary = parsed as Dictionary
	if typeof(root.get("sources", {})) == TYPE_DICTIONARY:
		_mode_data = _load_mode_data_from_sources(root.get("sources", {}) as Dictionary)
	else:
		_mode_data = root

func _load_mode_data_from_sources(sources: Dictionary) -> Dictionary:
	var out := {
		"entry_node": "entry",
		"max_party_size": 4,
		"starting_supplies": 40,
		"recruit_candidates_per_town": 3,
		"starting_party": [],
		"random_recruit_generation": {},
		"battle_profiles": {},
		"draft_entries": [],
		"passive_catalog": {},
		"relic_catalog": {},
		"nodes": [],
		"tower_generation": {},
		"theme_arcs": {},
		"theme_encounters": {},
	}

	var core_path := String(sources.get("core_tres", DEFAULT_CORE_CONFIG_PATH)).strip_edges()
	var core_data := _load_core_config(core_path)
	for key in core_data.keys():
		out[key] = core_data[key]

	var recruit_path := String(sources.get("random_recruit_json", DEFAULT_RANDOM_RECRUIT_PATH)).strip_edges()
	out["random_recruit_generation"] = _load_json_dictionary(recruit_path)

	var profiles_path := String(sources.get("battle_profiles_csv", DEFAULT_BATTLE_PROFILES_CSV_PATH)).strip_edges()
	out["battle_profiles"] = _load_battle_profiles_csv(profiles_path)

	var draft_path := String(sources.get("draft_entries_csv", DEFAULT_DRAFT_ENTRIES_CSV_PATH)).strip_edges()
	out["draft_entries"] = _load_draft_entries_csv(draft_path)

	var passive_path := String(sources.get("passive_skills_csv", DEFAULT_PASSIVE_SKILLS_CSV_PATH)).strip_edges()
	out["passive_catalog"] = _load_passive_catalog_csv(passive_path)

	var relics_path := String(sources.get("relics_csv", DEFAULT_RELICS_CSV_PATH)).strip_edges()
	out["relic_catalog"] = _load_relic_catalog_csv(relics_path)

	var nodes_path := String(sources.get("nodes_json", DEFAULT_NODES_PATH)).strip_edges()
	out["nodes"] = _load_nodes_json(nodes_path)

	var tower_gen_path := String(sources.get("tower_generation_json", DEFAULT_TOWER_GENERATION_PATH)).strip_edges()
	out["tower_generation"] = _load_json_dictionary(tower_gen_path)

	var theme_arcs_path := String(sources.get("theme_arcs_csv", DEFAULT_THEME_ARCS_CSV_PATH)).strip_edges()
	out["theme_arcs"] = _load_theme_arcs_csv(theme_arcs_path)

	var theme_encounters_path := String(sources.get("theme_encounters_csv", DEFAULT_THEME_ENCOUNTERS_CSV_PATH)).strip_edges()
	out["theme_encounters"] = _load_theme_encounters_csv(theme_encounters_path)

	return out

func _get_active_nodes() -> Array:
	var run_nodes: Variant = _run_state.get("run_nodes", [])
	if typeof(run_nodes) == TYPE_ARRAY and not (run_nodes as Array).is_empty():
		return (run_nodes as Array)
	return _mode_data.get("nodes", [])

func _build_run_nodes() -> void:
	var fallback_nodes: Variant = _mode_data.get("nodes", [])
	if typeof(fallback_nodes) != TYPE_ARRAY:
		_run_state["run_nodes"] = []
		return

	var tower_gen: Dictionary = _mode_data.get("tower_generation", {})
	var theme_arcs: Dictionary = _mode_data.get("theme_arcs", {})
	if tower_gen.is_empty() or theme_arcs.is_empty():
		_run_state["run_nodes"] = (fallback_nodes as Array).duplicate(true)
		_run_state["run_theme_ids"] = []
		return

	var segment_count := maxi(1, int(tower_gen.get("segment_count", 3)))
	var segment_min := clampi(int(tower_gen.get("segment_size_min", 3)), 2, 8)
	var segment_max := clampi(int(tower_gen.get("segment_size_max", 4)), segment_min, 8)
	var total_min := maxi(segment_count * segment_min, int(tower_gen.get("total_nodes_min", 10)))
	var total_max := maxi(total_min, int(tower_gen.get("total_nodes_max", 12)))
	var target_total := _rng.randi_range(total_min, total_max)
	var lane_min := clampi(int(tower_gen.get("lane_min", 2)), 1, 4)
	var lane_max := clampi(int(tower_gen.get("lane_max", 3)), lane_min, 4)
	var split_chance := clampi(int(tower_gen.get("split_chance_percent", 88)), 0, 100)
	var widen_chance := clampi(int(tower_gen.get("widen_chance_percent", 55)), 0, 100)
	var cross_link_chance := clampi(int(tower_gen.get("cross_link_chance_percent", 12)), 0, 100)

	var segment_lengths := _roll_segment_lengths(segment_count, segment_min, segment_max, target_total)
	if segment_lengths.is_empty():
		_run_state["run_nodes"] = (fallback_nodes as Array).duplicate(true)
		_run_state["run_theme_ids"] = []
		return

	var run_theme_ids := _select_run_theme_ids(segment_count)
	if run_theme_ids.size() < segment_count:
		_run_state["run_nodes"] = (fallback_nodes as Array).duplicate(true)
		_run_state["run_theme_ids"] = []
		return

	var nodes: Array[Dictionary] = []
	var entry_id := String(_mode_data.get("entry_node", "entry"))
	nodes.append({
		"id": entry_id,
		"type": "start",
		"floor": 0,
		"x": 0,
		"y": 0,
		"prev": [],
		"next": [],
	})

	var floor := 1
	var prev_node_ids: Array[String] = [entry_id]
	for seg_index in range(segment_lengths.size()):
		var segment_len := int(segment_lengths[seg_index])
		var theme_id := String(run_theme_ids[seg_index])
		var theme_row: Dictionary = theme_arcs.get(theme_id, {}) as Dictionary
		var segment_x_bias := _rng.randi_range(-1, 1)
		for step in range(segment_len):
			var is_boss_step := step >= segment_len - 1
			if step > 0 and _rng.randi_range(1, 100) <= 35:
				segment_x_bias = clampi(segment_x_bias + _rng.randi_range(-1, 1), -2, 2)
			var node_count := 1
			if not is_boss_step:
				if step == 0:
					node_count = lane_max if _rng.randi_range(1, 100) <= widen_chance else lane_min
					node_count = maxi(2, node_count)
				else:
					node_count = clampi(prev_node_ids.size(), lane_min, lane_max)
					if _rng.randi_range(1, 100) <= widen_chance and node_count < lane_max:
						node_count += 1
				if _rng.randi_range(1, 100) > split_chance and node_count > lane_min:
					node_count -= 1
				# A forward-only route cannot discard a branch before a merge node.
				# Keep at least one child for every node on the previous floor.
				node_count = maxi(node_count, prev_node_ids.size())
				if step >= segment_len - 2:
					node_count = clampi(node_count, 2, lane_max)

			var current_node_ids: Array[String] = []
			for lane in range(node_count):
				var node_type := "boss" if is_boss_step else _pick_segment_node_type(step, segment_len)
				var node_role := node_type
				var node_id := "f%02d_%s_%s_%d" % [floor, node_type, theme_id, lane]
				var battle_profile_id := ""
				if node_type in ["battle", "elite", "boss"]:
					battle_profile_id = _pick_profile_for_theme(theme_id, node_role, floor)
					if node_type == "boss":
						var theme_boss_profile := String(theme_row.get("boss_profile_id", "")).strip_edges()
						if theme_boss_profile != "":
							battle_profile_id = theme_boss_profile

				var title_key := String(theme_row.get("title_key", "roguelite.theme.unknown.title"))
				var desc_key := String(theme_row.get("desc_key", "roguelite.theme.unknown.desc"))
				if node_type == "boss":
					title_key = String(theme_row.get("boss_title_key", title_key))
					desc_key = String(theme_row.get("boss_desc_key", desc_key))

				var rewards := _build_default_node_rewards(node_type, floor)
				var soul_job_id := String(theme_row.get("soul_job_id", "")).strip_edges()
				if node_type == "boss" and soul_job_id != "":
					rewards["job_soul_id"] = soul_job_id
					rewards["grant_class_change"] = true

				var prev_ids: Array[String] = []
				if node_count == 1:
					for prev_id in prev_node_ids:
						if prev_id != "" and not prev_ids.has(prev_id):
							prev_ids.append(prev_id)
				else:
					if prev_node_ids.is_empty():
						prev_ids.append(entry_id)
					else:
						var primary_idx := 0
						if node_count > 1 and prev_node_ids.size() > 1:
							primary_idx = int(round(float(lane) * float(prev_node_ids.size() - 1) / float(node_count - 1)))
						primary_idx = clampi(primary_idx, 0, prev_node_ids.size() - 1)
						var primary_prev := String(prev_node_ids[primary_idx])
						if primary_prev != "":
							prev_ids.append(primary_prev)
						if prev_node_ids.size() > 1 and _rng.randi_range(1, 100) <= cross_link_chance:
							var secondary_idx := primary_idx + (1 if lane % 2 == 0 else -1)
							secondary_idx = clampi(secondary_idx, 0, prev_node_ids.size() - 1)
							if secondary_idx == primary_idx:
								secondary_idx = primary_idx + (-1 if primary_idx > 0 else 1)
								secondary_idx = clampi(secondary_idx, 0, prev_node_ids.size() - 1)
							var secondary_prev := String(prev_node_ids[secondary_idx])
							if secondary_prev != "" and not prev_ids.has(secondary_prev):
								prev_ids.append(secondary_prev)

				var node := {
					"id": node_id,
					"type": node_type,
					"floor": floor,
					"x": _lane_x_for_floor(node_count, lane) + segment_x_bias,
					"y": floor - 1,
					"theme_id": theme_id,
					"theme_arc_index": seg_index + 1,
					"node_role": node_role,
					"prev": prev_ids,
					"next": [],
					"title_key": title_key,
					"desc_key": desc_key,
					"rewards": rewards,
				}
				if battle_profile_id != "":
					node["battle_profile_id"] = battle_profile_id
					var encounter_profile: Dictionary = (_mode_data.get("battle_profiles", {}) as Dictionary).get(battle_profile_id, {}) as Dictionary
					node["enemy_type_tags"] = _to_string_array(encounter_profile.get("enemy_type_tags", []))
					node["threat_summary"] = String(encounter_profile.get("threat_summary", ""))
					node["primary_surface"] = String(encounter_profile.get("primary_surface", ""))
				nodes.append(node)

				for prev_id in prev_ids:
					for idx in range(nodes.size() - 1, -1, -1):
						var existing: Dictionary = nodes[idx]
						if String(existing.get("id", "")) != prev_id:
							continue
						var next_ids := _to_string_array(existing.get("next", []))
						if not next_ids.has(node_id):
							next_ids.append(node_id)
						existing["next"] = next_ids
						nodes[idx] = existing
						break

				current_node_ids.append(node_id)

			prev_node_ids = current_node_ids
			floor += 1

	_run_state["run_nodes"] = _repair_run_graph_connections(nodes, entry_id)
	_run_state["run_theme_ids"] = run_theme_ids

func _ensure_run_graph_has_forward_routes() -> void:
	var raw_nodes: Variant = _run_state.get("run_nodes", [])
	if typeof(raw_nodes) != TYPE_ARRAY or (raw_nodes as Array).is_empty():
		return
	var entry_id := String(_mode_data.get("entry_node", "entry"))
	_run_state["run_nodes"] = _repair_run_graph_connections(raw_nodes as Array, entry_id)
	_rebuild_accessible_nodes()

func _repair_run_graph_connections(raw_nodes: Array, entry_id: String) -> Array:
	# The tower renderer draws from `next`, while progression reads `prev`.
	# Rebuild both directions from one canonical graph so a generated node cannot
	# become visually disconnected when an incremental link update is missed.
	var nodes_by_id: Dictionary = {}
	var node_order: Array[String] = []
	for raw_node in raw_nodes:
		if typeof(raw_node) != TYPE_DICTIONARY:
			continue
		var node: Dictionary = (raw_node as Dictionary).duplicate(true)
		var node_id := String(node.get("id", "")).strip_edges()
		if node_id == "" or nodes_by_id.has(node_id):
			continue
		node["prev"] = _to_string_array(node.get("prev", []))
		node["next"] = []
		nodes_by_id[node_id] = node
		node_order.append(node_id)

	if not nodes_by_id.has(entry_id):
		return raw_nodes

	for node_id in node_order:
		if node_id == entry_id:
			continue
		var node: Dictionary = nodes_by_id[node_id]
		var parents: Array[String] = []
		for parent_id in _to_string_array(node.get("prev", [])):
			if parent_id != node_id and nodes_by_id.has(parent_id) and not parents.has(parent_id):
				parents.append(parent_id)
		if parents.is_empty():
			var fallback_parent := _pick_run_graph_parent(node, nodes_by_id, entry_id)
			if fallback_parent != "":
				parents.append(fallback_parent)
		node["prev"] = parents
		nodes_by_id[node_id] = node

	_rebuild_run_graph_next_links(nodes_by_id, node_order, entry_id)
	_repair_run_graph_forward_exits(nodes_by_id, node_order)
	_rebuild_run_graph_next_links(nodes_by_id, node_order, entry_id)
	var reachable := _collect_reachable_run_nodes(nodes_by_id, entry_id)
	for node_id in node_order:
		if node_id == entry_id or reachable.has(node_id):
			continue
		var node: Dictionary = nodes_by_id[node_id]
		var fallback_parent := _pick_run_graph_parent(node, nodes_by_id, entry_id, reachable)
		if fallback_parent == "":
			continue
		var parents := _to_string_array(node.get("prev", []))
		if not parents.has(fallback_parent):
			parents.append(fallback_parent)
			node["prev"] = parents
			nodes_by_id[node_id] = node
			_rebuild_run_graph_next_links(nodes_by_id, node_order, entry_id)
			reachable = _collect_reachable_run_nodes(nodes_by_id, entry_id)

	var repaired_nodes: Array[Dictionary] = []
	for node_id in node_order:
		repaired_nodes.append(nodes_by_id[node_id] as Dictionary)
	return repaired_nodes

func _repair_run_graph_forward_exits(nodes_by_id: Dictionary, node_order: Array[String]) -> void:
	var last_floor := 0
	for node_id in node_order:
		last_floor = maxi(last_floor, int((nodes_by_id[node_id] as Dictionary).get("floor", 0)))
	for node_id in node_order:
		var node: Dictionary = nodes_by_id[node_id]
		var node_floor := int(node.get("floor", 0))
		if node_floor >= last_floor or not _to_string_array(node.get("next", [])).is_empty():
			continue
		var child_id := _pick_run_graph_child(node, nodes_by_id)
		if child_id == "":
			continue
		var child: Dictionary = nodes_by_id[child_id]
		var parents := _to_string_array(child.get("prev", []))
		if not parents.has(node_id):
			parents.append(node_id)
			child["prev"] = parents
			nodes_by_id[child_id] = child

func _pick_run_graph_child(node: Dictionary, nodes_by_id: Dictionary) -> String:
	var node_floor := int(node.get("floor", 0))
	var node_x := int(node.get("x", 0))
	var best_id := ""
	var best_floor := 999999
	var best_distance := 999999
	for raw_id in nodes_by_id.keys():
		var candidate_id := String(raw_id)
		var candidate: Dictionary = nodes_by_id[candidate_id]
		var candidate_floor := int(candidate.get("floor", 0))
		if candidate_floor <= node_floor:
			continue
		var distance := absi(int(candidate.get("x", 0)) - node_x)
		if candidate_floor < best_floor or (candidate_floor == best_floor and distance < best_distance):
			best_id = candidate_id
			best_floor = candidate_floor
			best_distance = distance
	return best_id

func _pick_run_graph_parent(node: Dictionary, nodes_by_id: Dictionary, entry_id: String, allowed_ids: Dictionary = {}) -> String:
	var node_floor := int(node.get("floor", 0))
	var node_x := int(node.get("x", 0))
	var best_id := ""
	var best_floor := -1
	var best_distance := 999999
	for raw_id in nodes_by_id.keys():
		var candidate_id := String(raw_id)
		if candidate_id == String(node.get("id", "")):
			continue
		if not allowed_ids.is_empty() and not allowed_ids.has(candidate_id):
			continue
		var candidate: Dictionary = nodes_by_id[candidate_id]
		var candidate_floor := int(candidate.get("floor", -1))
		if candidate_floor >= node_floor:
			continue
		var distance := absi(int(candidate.get("x", 0)) - node_x)
		if candidate_floor > best_floor or (candidate_floor == best_floor and distance < best_distance):
			best_id = candidate_id
			best_floor = candidate_floor
			best_distance = distance
	if best_id != "":
		return best_id
	return entry_id if nodes_by_id.has(entry_id) else ""

func _rebuild_run_graph_next_links(nodes_by_id: Dictionary, node_order: Array[String], entry_id: String) -> void:
	for node_id in node_order:
		var node: Dictionary = nodes_by_id[node_id]
		node["next"] = []
		nodes_by_id[node_id] = node
	for node_id in node_order:
		if node_id == entry_id:
			continue
		var node: Dictionary = nodes_by_id[node_id]
		for parent_id in _to_string_array(node.get("prev", [])):
			if not nodes_by_id.has(parent_id):
				continue
			var parent: Dictionary = nodes_by_id[parent_id]
			var next_ids := _to_string_array(parent.get("next", []))
			if not next_ids.has(node_id):
				next_ids.append(node_id)
			parent["next"] = next_ids
			nodes_by_id[parent_id] = parent

func _collect_reachable_run_nodes(nodes_by_id: Dictionary, entry_id: String) -> Dictionary:
	var reachable: Dictionary = {}
	if not nodes_by_id.has(entry_id):
		return reachable
	var pending: Array[String] = [entry_id]
	while not pending.is_empty():
		var node_id: String = pending.pop_front()
		if reachable.has(node_id) or not nodes_by_id.has(node_id):
			continue
		reachable[node_id] = true
		var node: Dictionary = nodes_by_id[node_id]
		for next_id in _to_string_array(node.get("next", [])):
			if not reachable.has(next_id):
				pending.append(next_id)
	return reachable

func _roll_segment_lengths(segment_count: int, segment_min: int, segment_max: int, target_total: int) -> Array[int]:
	if segment_count <= 0:
		return []
	var lengths: Array[int] = []
	for _i in range(segment_count):
		lengths.append(segment_min)
	var remainder := target_total - (segment_count * segment_min)
	while remainder > 0:
		var candidates: Array[int] = []
		for i in range(lengths.size()):
			if int(lengths[i]) < segment_max:
				candidates.append(i)
		if candidates.is_empty():
			break
		var pick_idx := candidates[_rng.randi_range(0, candidates.size() - 1)]
		lengths[pick_idx] = int(lengths[pick_idx]) + 1
		remainder -= 1
	return lengths

func _select_run_theme_ids(segment_count: int) -> Array[String]:
	var theme_ids: Array[String] = []
	var catalog: Dictionary = _mode_data.get("theme_arcs", {})
	for raw_id in catalog.keys():
		var theme_id := String(raw_id).strip_edges()
		if theme_id != "":
			theme_ids.append(theme_id)
	if theme_ids.is_empty():
		return []

	var picked: Array[String] = []
	var required_ids := _get_required_theme_ids_for_run()
	for segment_index in range(1, segment_count + 1):
		var candidates: Array[String] = []
		for theme_id in theme_ids:
			if picked.has(theme_id):
				continue
			var row: Dictionary = catalog.get(theme_id, {}) as Dictionary
			if segment_index < int(row.get("min_segment", 1)) or segment_index > int(row.get("max_segment", 99)):
				continue
			candidates.append(theme_id)
		for required in required_ids:
			if candidates.has(required):
				picked.append(required)
				candidates.clear()
				break
		if candidates.is_empty():
			if picked.size() < segment_index:
				return []
			continue
		picked.append(candidates[_rng.randi_range(0, candidates.size() - 1)])
	return picked

func _get_required_theme_ids_for_run() -> Array[String]:
	if EventBus != null and EventBus.has_method("get_roguelite_required_theme_ids"):
		var raw: Variant = EventBus.get_roguelite_required_theme_ids()
		return _normalize_string_array(raw)
	return []

func _lane_x_for_floor(node_count: int, lane: int) -> int:
	match node_count:
		1:
			return 0
		2:
			return -2 if lane == 0 else 2
		3:
			if lane == 0:
				return -3
			if lane == 1:
				return 0
			return 3
		4:
			if lane == 0:
				return -4
			if lane == 1:
				return -1
			if lane == 2:
				return 1
			return 4
		_:
			var center := float(node_count - 1) * 0.5
			return int(round((float(lane) - center) * 2.0))

func _pick_segment_node_type(step_index: int, segment_len: int) -> String:
	if step_index >= segment_len - 1:
		return "boss"
	if step_index == 0:
		return "battle"
	var roll := _rng.randi_range(1, 100)
	if roll <= 55:
		return "battle"
	if roll <= 72:
		return "elite"
	if roll <= 86:
		return "event"
	return "supply"

func _build_default_node_rewards(node_type: String, floor: int) -> Dictionary:
	match node_type:
		"boss":
			return {"supplies": 14 + floor}
		"elite":
			return {"supplies": 9 + int(floor / 2)}
		"battle":
			return {"supplies": 7 + int(floor / 3)}
		"event":
			return {"supplies": 6 + int(floor / 3)}
		"supply":
			return {"supplies": 10 + int(floor / 3)}
		_:
			return {"supplies": 6}

func _pick_profile_for_theme(theme_id: String, node_role: String, floor: int = 1) -> String:
	var encounters: Dictionary = _mode_data.get("theme_encounters", {})
	if encounters.has(theme_id):
		var row: Dictionary = encounters[theme_id] as Dictionary
		var role_profiles := _to_string_array(row.get(node_role, []))
		if not role_profiles.is_empty():
			return _pick_profile_for_floor(role_profiles, floor)
		var battle_profiles := _to_string_array(row.get("battle", []))
		if not battle_profiles.is_empty() and node_role in ["battle", "event", "supply"]:
			return _pick_profile_for_floor(battle_profiles, floor)
	match node_role:
		"elite":
			return "elite_guard"
		"boss":
			return "boss_gate"
		_:
			return "opening_skirmish"

func _pick_profile_for_floor(profile_ids: Array[String], floor: int) -> String:
	var profiles: Dictionary = _mode_data.get("battle_profiles", {})
	var eligible: Array[String] = []
	for profile_id in profile_ids:
		var profile: Dictionary = profiles.get(profile_id, {}) as Dictionary
		if profile.is_empty():
			continue
		if floor >= int(profile.get("min_floor", 1)) and floor <= int(profile.get("max_floor", 99)):
			eligible.append(profile_id)
	if eligible.is_empty():
		return ""
	return eligible[_rng.randi_range(0, eligible.size() - 1)]

func _load_theme_arcs_csv(path: String) -> Dictionary:
	var arcs: Dictionary = {}
	for row in _load_csv_rows(path):
		var theme_id := String(row.get("id", "")).strip_edges().to_lower()
		if theme_id == "":
			continue
		arcs[theme_id] = {
			"id": theme_id,
			"title_key": String(row.get("title_key", "")).strip_edges(),
			"desc_key": String(row.get("desc_key", "")).strip_edges(),
			"boss_profile_id": String(row.get("boss_profile_id", "")).strip_edges(),
			"boss_title_key": String(row.get("boss_title_key", "")).strip_edges(),
			"boss_desc_key": String(row.get("boss_desc_key", "")).strip_edges(),
			"soul_job_id": String(row.get("soul_job_id", "")).strip_edges().to_lower(),
			"min_segment": _to_int_or_default(String(row.get("min_segment", "")), 1),
			"max_segment": _to_int_or_default(String(row.get("max_segment", "")), 99),
		}
	return arcs

func _load_theme_encounters_csv(path: String) -> Dictionary:
	var out: Dictionary = {}
	for row in _load_csv_rows(path):
		var theme_id := String(row.get("theme_id", "")).strip_edges().to_lower()
		var node_role := String(row.get("node_role", "battle")).strip_edges().to_lower()
		if theme_id == "" or node_role == "":
			continue
		if not out.has(theme_id):
			out[theme_id] = {}
		var per_theme: Dictionary = out[theme_id] as Dictionary
		per_theme[node_role] = _split_pipe_values(String(row.get("battle_profile_ids", "")))
		out[theme_id] = per_theme
	return out

func _load_core_config(path: String) -> Dictionary:
	var core_path := path if path != "" else DEFAULT_CORE_CONFIG_PATH
	var resource: Resource = load(core_path)
	if resource == null:
		push_warning("RogueliteRun: failed to load core config %s" % core_path)
		return {}
	if not (resource is RogueliteCoreConfig):
		push_warning("RogueliteRun: invalid core config type at %s" % core_path)
		return {}
	var config: RogueliteCoreConfig = resource as RogueliteCoreConfig
	var starting_party: Array[String] = []
	for raw_unit_id in config.starting_party:
		var unit_id := String(raw_unit_id).strip_edges().to_lower()
		if unit_id != "":
			starting_party.append(unit_id)
	return {
		"entry_node": String(config.entry_node).strip_edges(),
		"max_party_size": int(config.max_party_size),
		"starting_supplies": int(config.starting_supplies),
		"recruit_candidates_per_town": int(config.recruit_candidates_per_town),
		"starting_party": starting_party,
	}

func _load_json_dictionary(path: String) -> Dictionary:
	if path == "":
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("RogueliteRun: failed to open json %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("RogueliteRun: invalid json dictionary %s" % path)
		return {}
	return (parsed as Dictionary).duplicate(true)

func _load_nodes_json(path: String) -> Array:
	if path == "":
		return []
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("RogueliteRun: failed to open nodes json %s" % path)
		return []
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) == TYPE_ARRAY:
		return (parsed as Array).duplicate(true)
	if typeof(parsed) == TYPE_DICTIONARY:
		var root: Dictionary = parsed as Dictionary
		if typeof(root.get("nodes", [])) == TYPE_ARRAY:
			return (root.get("nodes", []) as Array).duplicate(true)
	push_warning("RogueliteRun: invalid nodes json root %s" % path)
	return []

func _load_battle_profiles_csv(path: String) -> Dictionary:
	var profiles: Dictionary = {}
	for row in _load_csv_rows(path):
		var profile_id := String(row.get("id", "")).strip_edges()
		if profile_id == "":
			continue
		var width := maxi(8, _to_int_or_default(String(row.get("map_width", "")), 13))
		var height := maxi(8, _to_int_or_default(String(row.get("map_height", "")), 13))
		profiles[profile_id] = {
			"map_size": [width, height],
			"difficulty_id": String(row.get("difficulty_id", "")).strip_edges(),
			"min_floor": _to_int_or_default(String(row.get("min_floor", "")), 1),
			"max_floor": _to_int_or_default(String(row.get("max_floor", "")), 99),
			"enemy_unit_ids": _split_pipe_values(String(row.get("enemy_unit_ids", ""))),
			"enemy_type_tags": _split_pipe_values(String(row.get("enemy_type_tags", ""))),
			"threat_summary": String(row.get("threat_summary", "")).strip_edges(),
			"primary_surface": String(row.get("primary_surface", "")).strip_edges(),
			"terrain_contract": String(row.get("terrain_contract", "")).strip_edges(),
			"note_key": String(row.get("note_key", "")).strip_edges(),
		}
	return profiles

func _load_draft_entries_csv(path: String) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for row in _load_csv_rows(path):
		var entry_id := String(row.get("id", "")).strip_edges()
		if entry_id == "":
			continue
		var effect_type := String(row.get("effect_type", "")).strip_edges()
		var effect: Dictionary = {"type": effect_type}
		match effect_type:
			"stat_bonus":
				effect["target_unit_ids"] = _split_pipe_values(String(row.get("target_unit_ids", "")))
				effect["stats"] = _parse_json_dict_cell(String(row.get("stat_bonus_json", "")))
			"grant_skill":
				effect["target_class_id"] = String(row.get("target_class_id", "")).strip_edges()
				effect["skill_id"] = String(row.get("skill_id", "")).strip_edges()
			"upgrade_skill":
				effect["target_class_id"] = String(row.get("target_class_id", "")).strip_edges()
				effect["skill_id"] = String(row.get("skill_id", "")).strip_edges()
				effect["base_skill_id"] = String(row.get("base_skill_id", "")).strip_edges().to_lower()
			"grant_relic":
				effect["relic_id"] = String(row.get("relic_id", "")).strip_edges()
			"supplies":
				effect["amount"] = _to_int_or_default(String(row.get("supplies_amount", "")), 0)
			"grant_passive":
				effect["passive_id"] = String(row.get("passive_id", "")).strip_edges().to_lower()
		entries.append({
			"id": entry_id,
			"category": String(row.get("category", "")).strip_edges(),
			"title_key": String(row.get("title_key", "")).strip_edges(),
			"desc_key": String(row.get("desc_key", "")).strip_edges(),
			"title_fallback": String(row.get("title_fallback", "")).strip_edges(),
			"desc_fallback": String(row.get("desc_fallback", "")).strip_edges(),
			"effect": effect,
		})
	return entries

func _load_passive_catalog_csv(path: String) -> Dictionary:
	var passives: Dictionary = {}
	for row in _load_csv_rows(path):
		var passive_id := String(row.get("passive_id", "")).strip_edges().to_lower()
		if passive_id == "":
			continue
		passives[passive_id] = {
			"id": passive_id,
			"title": String(row.get("title", "")).strip_edges(),
			"description": String(row.get("description", "")).strip_edges(),
			"tags": String(row.get("tags", "")).strip_edges(),
			"title_key": String(row.get("title_key", "")).strip_edges(),
			"desc_key": String(row.get("desc_key", "")).strip_edges(),
		}
	return passives

func _load_relic_catalog_csv(path: String) -> Dictionary:
	var relics: Dictionary = {}
	for row in _load_csv_rows(path):
		var relic_id := String(row.get("id", "")).strip_edges().to_lower()
		if relic_id == "":
			continue
		relics[relic_id] = {
			"id": relic_id,
			"title_key": String(row.get("title_key", "")).strip_edges(),
			"desc_key": String(row.get("desc_key", "")).strip_edges(),
			"passive_skill_ids": _split_pipe_values(String(row.get("passive_skill_ids", "")).to_lower()),
			"active_skill_ids": _split_pipe_values(String(row.get("active_skill_ids", "")).to_lower()),
			"stat_bonus": _parse_json_dict_cell(String(row.get("stat_bonus_json", ""))),
		}
	return relics

func _load_csv_rows(path: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if path == "":
		return rows
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("RogueliteRun: failed to open csv %s" % path)
		return rows
	var header := file.get_csv_line()
	if header.is_empty():
		push_warning("RogueliteRun: csv header is empty %s" % path)
		return rows
	while not file.eof_reached():
		var raw_row := file.get_csv_line()
		if raw_row.is_empty():
			continue
		if raw_row.size() == 1 and String(raw_row[0]).strip_edges() == "":
			continue
		if String(raw_row[0]).strip_edges().begins_with("#"):
			continue
		var row: Dictionary = {}
		for index in range(header.size()):
			var key := String(header[index]).strip_edges()
			if key == "":
				continue
			var value := ""
			if index < raw_row.size():
				value = String(raw_row[index]).strip_edges()
			row[key] = value
		var row_id := String(row.get("id", "")).strip_edges()
		if row_id.begins_with("#"):
			continue
		rows.append(row)
	return rows

func _to_int_or_default(text: String, fallback: int) -> int:
	if text.is_valid_int():
		return int(text)
	return fallback

func _split_pipe_values(text: String) -> Array[String]:
	var out: Array[String] = []
	if text == "":
		return out
	for raw in text.split("|", false):
		var value := String(raw).strip_edges()
		if value != "":
			out.append(value)
	return out

func _parse_json_dict_cell(text: String) -> Dictionary:
	if text == "":
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return (parsed as Dictionary).duplicate(true)

static func _make_default_unit_state() -> Dictionary:
	return {
		"stat_bonus": {},
		"bonus_skill_ids": ["", "", ""],
		"relic_ids": [],
	}

static func _make_empty_run_state() -> Dictionary:
	return {
		"active": false,
		"stage": "idle",
		"supplies": 0,
		"max_party_size": 4,
		"completed_node_ids": [],
		"accessible_node_ids": [],
		"party_unit_states": {},
		"recruit_candidates": [],
		"draft_choices": [],
		"draft_picks_remaining": 0,
		"team_passive_ids": [],
		"relic_backpack": [],
		"selected_node_id": "",
		"current_node_id": "",
		"casualty_records": [],
		"cleared_floors": 0,
		"runtime_units": {},
		"run_nodes": [],
		"run_theme_ids": [],
	}
