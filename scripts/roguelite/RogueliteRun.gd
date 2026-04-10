extends Node

@onready var EventBus: Node = get_node("/root/EventBus")

const MODE_DATA_PATH := "res://resources/roguelite/roguelite_mode.json"
const DEFAULT_CORE_CONFIG_PATH := "res://resources/roguelite/roguelite_core_config.tres"
const DEFAULT_RANDOM_RECRUIT_PATH := "res://resources/roguelite/roguelite_random_recruit_generation.json"
const DEFAULT_BATTLE_PROFILES_CSV_PATH := "res://resources/roguelite/roguelite_battle_profiles.csv"
const DEFAULT_DRAFT_ENTRIES_CSV_PATH := "res://resources/roguelite/roguelite_draft_entries.csv"
const DEFAULT_RELICS_CSV_PATH := "res://resources/roguelite/roguelite_relics.csv"
const DEFAULT_GRAVESTONE_RULES_CSV_PATH := "res://resources/roguelite/roguelite_gravestone_buff_rules.csv"
const DEFAULT_NODES_PATH := "res://resources/roguelite/roguelite_nodes.json"
const BATTLE_DIFFICULTY_CONFIG_PATH := "res://resources/roguelite/roguelite_battle_difficulty.tres"
const UNIT_DATA_CSV := "res://resources/units/unit_data.csv"
const TOWN_SCENE := "res://scenes/roguelite/RogueliteTownScene.tscn"
const TOWER_SCENE := "res://scenes/roguelite/RogueliteTowerScene.tscn"
const DRAFT_SCENE := "res://scenes/roguelite/RogueliteDraftScene.tscn"
const BATTLE_SCENE := "res://scenes/battle/AreaNodeEncounterBattleScene.tscn"

const UnitDataCsvLoader = preload("res://scripts/units/UnitDataCsvLoader.gd")
const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")
const ClassDataLoader = preload("res://scripts/units/ClassDataLoader.gd")
const EquipmentDataCsvLoader = preload("res://scripts/units/EquipmentDataCsvLoader.gd")
const InventoryClass = preload("res://scripts/units/Inventory.gd")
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
	"gravestones": [],
	"bonus_recruit_ids": [],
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
		return
	if not is_run_active():
		start_new_run()

func start_new_run() -> void:
	_load_mode_data()
	_run_state = _make_empty_run_state()
	_run_state["active"] = true
	_run_state["stage"] = "town"
	_run_state["max_party_size"] = int(_mode_data.get("max_party_size", 4))
	_run_state["supplies"] = int(_mode_data.get("starting_supplies", 40))
	_run_state["completed_node_ids"] = [String(_mode_data.get("entry_node", "entry"))]
	_run_state["party_unit_states"] = {}
	_run_state["draft_choices"] = []
	_run_state["relic_backpack"] = []
	_run_state["selected_node_id"] = ""
	_run_state["current_node_id"] = ""
	_run_state["casualty_records"] = []
	_run_state["cleared_floors"] = 0
	_run_state["runtime_units"] = {}
	_runtime_unit_catalog.clear()

	var starting_party: Array = _mode_data.get("starting_party", [])
	var normalized_party: Array[String] = []
	for raw_unit_id in starting_party:
		var unit_id := String(raw_unit_id).strip_edges().to_lower()
		if unit_id == "":
			continue
		normalized_party.append(unit_id)
		_run_state["party_unit_states"][unit_id] = _make_default_unit_state()

	if EventBus != null and EventBus.has_method("reset_party_loadout_state"):
		EventBus.reset_party_loadout_state(normalized_party)
	elif EventBus != null and EventBus.has_method("set_party_unit_ids"):
		EventBus.set_party_unit_ids(normalized_party)

	_apply_cemetery_buffs()
	_refresh_recruit_candidates()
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
	if EventBus != null and EventBus.has_method("ensure_party_loadout_state"):
		EventBus.ensure_party_loadout_state(result)
	return result

func get_recruit_candidates() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for raw_candidate in _run_state.get("recruit_candidates", []):
		if typeof(raw_candidate) == TYPE_DICTIONARY:
			result.append((raw_candidate as Dictionary).duplicate(true))
	return result

func recruit_unit(unit_id: String) -> Dictionary:
	var normalized := unit_id.strip_edges().to_lower()
	if normalized == "":
		return {"ok": false, "message": GameText.text("roguelite.town.recruit_invalid", "Invalid recruit selection.")}
	var party_ids := get_party_unit_ids()
	if party_ids.size() >= int(_run_state.get("max_party_size", 4)):
		return {"ok": false, "message": GameText.text("roguelite.town.party_full", "Party is already full.")}
	if party_ids.has(normalized):
		return {"ok": false, "message": GameText.text("roguelite.town.already_recruited", "This unit is already in the party.")}

	var cost := _candidate_cost(normalized)
	if int(_run_state.get("supplies", 0)) < cost:
		return {"ok": false, "message": GameText.text("roguelite.town.not_enough_supplies", "Not enough supplies.")}
	var candidate := _candidate_for_unit_id(normalized)

	_run_state["supplies"] = int(_run_state.get("supplies", 0)) - cost
	_run_state["party_unit_states"][normalized] = _make_default_unit_state()
	if not candidate.is_empty() and typeof(candidate.get("runtime_unit_data", {})) == TYPE_DICTIONARY:
		var runtime_units: Dictionary = _run_state.get("runtime_units", {})
		runtime_units[normalized] = (candidate.get("runtime_unit_data", {}) as Dictionary).duplicate(true)
		_run_state["runtime_units"] = runtime_units
		_runtime_unit_catalog.erase(normalized)
	if EventBus != null and EventBus.has_method("add_party_unit_id"):
		EventBus.add_party_unit_id(normalized)
	elif EventBus != null and EventBus.has_method("set_party_unit_ids"):
		party_ids.append(normalized)
		EventBus.set_party_unit_ids(party_ids)

	var next_candidates: Array = []
	for raw_candidate in _run_state.get("recruit_candidates", []):
		if typeof(raw_candidate) != TYPE_DICTIONARY:
			continue
		var candidate_row: Dictionary = raw_candidate
		if String(candidate_row.get("unit_id", "")) == normalized:
			continue
		next_candidates.append(candidate_row)
	_run_state["recruit_candidates"] = next_candidates
	_refresh_recruit_candidates()
	return {"ok": true, "message": GameText.text("roguelite.town.recruit_success", "Recruit joined the expedition.")}

func can_depart_town() -> bool:
	return get_party_unit_ids().size() >= 2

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

func get_cemetery_capacity() -> int:
	return int(_mode_data.get("cemetery_capacity", 5))

func get_cemetery_count() -> int:
	var count := 0
	for raw in _persistent_state.get("gravestones", []):
		if typeof(raw) == TYPE_DICTIONARY and bool((raw as Dictionary).get("in_cemetery", false)):
			count += 1
	return count

func dismiss_gravestone(grave_id: String) -> void:
	for raw in _persistent_state.get("gravestones", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var g: Dictionary = raw
		if String(g.get("grave_id", "")) == grave_id:
			g["in_cemetery"] = false
			break

func place_gravestone(grave_id: String) -> Dictionary:
	if get_cemetery_count() >= get_cemetery_capacity():
		return {"ok": false, "message": GameText.text("roguelite.town.cemetery_full", "Cemetery is full.")}
	for raw in _persistent_state.get("gravestones", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var g: Dictionary = raw
		if String(g.get("grave_id", "")) == grave_id:
			g["in_cemetery"] = true
			return {"ok": true, "message": ""}
	return {"ok": false, "message": ""}

func get_gravestone_rows() -> Array[Dictionary]:
	var cemetery_rows: Array[Dictionary] = []
	var pending_rows: Array[Dictionary] = []
	for raw in _persistent_state.get("gravestones", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var g: Dictionary = raw
		var unit_id := String(g.get("unit_id", "")).strip_edges().to_lower()
		var row := {
			"grave_id": String(g.get("grave_id", "")),
			"unit_id": unit_id,
			"name": String(g.get("name", unit_id)),
			"class_id": String(g.get("class_id", "")),
			"floor": int(g.get("floor", 0)),
			"in_cemetery": bool(g.get("in_cemetery", false)),
			"achievements": (g.get("achievements", []) as Array).duplicate(),
			"buff_title": GameText.text(String(g.get("buff_title_key", "")), ""),
			"buff_desc": GameText.text(String(g.get("buff_desc_key", "")), ""),
		}
		if bool(g.get("in_cemetery", false)):
			cemetery_rows.append(row)
		else:
			pending_rows.append(row)
	var result: Array[Dictionary] = []
	result.append_array(cemetery_rows)
	result.append_array(pending_rows)
	return result

func get_recent_summary() -> Dictionary:
	return _recent_summary.duplicate(true)

func clear_recent_summary() -> void:
	_recent_summary.clear()

func get_tower_nodes() -> Array[Dictionary]:
	var completed := _completed_lookup()
	var accessible := _accessible_lookup()
	var selected_id := String(_run_state.get("selected_node_id", ""))
	var rows: Array[Dictionary] = []
	for raw_node in _mode_data.get("nodes", []):
		if typeof(raw_node) != TYPE_DICTIONARY:
			continue
		var node: Dictionary = raw_node
		var node_id := String(node.get("id", "")).strip_edges()
		if node_id == String(_mode_data.get("entry_node", "entry")):
			continue
		rows.append({
			"id": node_id,
			"type": String(node.get("type", "battle")),
			"title": GameText.text(String(node.get("title_key", "")), node_id),
			"description": GameText.text(String(node.get("desc_key", "")), ""),
			"x": int(node.get("x", 0)),
			"y": int(node.get("y", 0)),
			"floor": int(node.get("floor", 0)),
			"status": _node_status_for_ui(node_id, completed, accessible),
			"selected": node_id == selected_id,
		})
	return rows

func get_tower_edges() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for raw_node in _mode_data.get("nodes", []):
		if typeof(raw_node) != TYPE_DICTIONARY:
			continue
		var node: Dictionary = raw_node
		var from_id := String(node.get("id", ""))
		if from_id == String(_mode_data.get("entry_node", "entry")):
			continue
		for raw_next in node.get("next", []):
			result.append({"from": from_id, "to": String(raw_next)})
	for raw_start in _mode_data.get("nodes", []):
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
	return {
		"id": selected_id,
		"title": GameText.text(String(node.get("title_key", "")), selected_id),
		"description": GameText.text(String(node.get("desc_key", "")), ""),
		"type": String(node.get("type", "battle")),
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

func get_draft_choices() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for raw_choice in _run_state.get("draft_choices", []):
		if typeof(raw_choice) != TYPE_DICTIONARY:
			continue
		var choice: Dictionary = raw_choice
		rows.append({
			"id": String(choice.get("id", "")),
			"title": GameText.text(String(choice.get("title_key", "")), String(choice.get("id", ""))),
			"description": GameText.text(String(choice.get("desc_key", "")), ""),
			"category": String(choice.get("category", "growth")),
		})
	return rows

func apply_draft_choice(choice_id: String) -> Dictionary:
	var normalized := choice_id.strip_edges()
	for raw_choice in _run_state.get("draft_choices", []):
		if typeof(raw_choice) != TYPE_DICTIONARY:
			continue
		var choice: Dictionary = raw_choice
		if String(choice.get("id", "")) != normalized:
			continue
		_apply_draft_effect(choice)
		_run_state["draft_choices"] = []
		_run_state["stage"] = "tower"
		_run_state["selected_node_id"] = ""
		return {"ok": true, "message": GameText.text("roguelite.draft.applied", "Draft option applied.")}
	return {"ok": false, "message": GameText.text("roguelite.draft.invalid", "Draft option is no longer available.")}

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
		_finish_run(true)
		return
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
	_apply_battle_difficulty_to_generator(gen, rule)
	gen.player_unit_ids = get_party_unit_ids()
	gen.enemy_unit_ids = _to_string_array(profile.get("enemy_unit_ids", []))
	var config = gen.generate()
	if config == null:
		return {}
	return {
		"cache_size": Vector2i(gen.map_width, gen.map_height),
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
	gen.allow_obstacles = bool(rule.get("allow_obstacles", true))
	gen.obstacle_density = clampf(float(rule.get("obstacle_density", 0.12)), 0.0, 0.95)
	gen.ramp_density = clampf(float(rule.get("ramp_density", 0.5)), 0.0, 1.0)
	gen.surface_coverage = clampf(float(rule.get("surface_coverage", 0.25)), 0.0, 0.95)
	gen.cluster_strength = clampf(float(rule.get("cluster_strength", 0.5)), 0.0, 1.0)
	gen.attack_direction = clampi(int(rule.get("attack_direction", RandomMapGeneratorScript.ATTACK_DIR_S_N)), 0, RandomMapGeneratorScript.ATTACK_DIR_RANDOM)
	gen.allowed_surfaces = _to_string_array(rule.get("allowed_surfaces", []))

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
	var pool: Array = _mode_data.get("draft_entries", [])
	var categories := ["growth", "relic", "skill"]
	var picks: Array[Dictionary] = []
	for category in categories:
		var eligible: Array[Dictionary] = []
		for raw_entry in pool:
			if typeof(raw_entry) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = raw_entry
			if String(entry.get("category", "")) != category:
				continue
			if not _entry_is_eligible(entry):
				continue
			eligible.append(entry)
		if eligible.is_empty():
			continue
		picks.append((eligible[_rng.randi_range(0, eligible.size() - 1)] as Dictionary).duplicate(true))
	_run_state["draft_choices"] = picks

func _entry_is_eligible(entry: Dictionary) -> bool:
	var effect: Dictionary = entry.get("effect", {})
	var effect_type := String(effect.get("type", ""))
	if effect_type == "grant_skill":
		var skill_id := String(effect.get("skill_id", "")).strip_edges().to_lower()
		var unit_id := _resolve_effect_target_unit(effect)
		if unit_id == "":
			return false
		var state := _get_party_unit_state(unit_id)
		var bonus_skill_ids: Array = state.get("bonus_skill_ids", [])
		if bonus_skill_ids.has(skill_id):
			return false
	if effect_type == "grant_relic":
		var relic_id := String(effect.get("relic_id", "")).strip_edges().to_lower()
		if relic_id == "" or _get_relic_definition(relic_id).is_empty():
			return false
		return not _has_relic_in_party_or_backpack(relic_id)
	return _resolve_effect_target_unit(effect) != "" or effect_type in ["grant_item", "grant_relic", "supplies"]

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
				var skills: Array = state.get("bonus_skill_ids", [])
				if not skills.has(skill_id):
					skills.append(skill_id)
					state["bonus_skill_ids"] = skills
					(_run_state["party_unit_states"] as Dictionary)[skill_target] = state
		"grant_item":
			var item_id := String(effect.get("item_id", "")).strip_edges().to_lower()
			if EventBus != null and EventBus.has_method("add_party_shared_bag_item"):
				EventBus.add_party_shared_bag_item(item_id)
		"grant_relic":
			var relic_id := String(effect.get("relic_id", "")).strip_edges().to_lower()
			_add_relic_to_backpack(relic_id)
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
	var bag_item := String(rewards.get("bag_item", "")).strip_edges().to_lower()
	if bag_item != "" and EventBus != null and EventBus.has_method("add_party_shared_bag_item"):
		EventBus.add_party_shared_bag_item(bag_item)
	var bonus_recruit := String(rewards.get("bonus_recruit_unit_id", "")).strip_edges().to_lower()
	if bonus_recruit != "" and not (_persistent_state["bonus_recruit_ids"] as Array).has(bonus_recruit):
		(_persistent_state["bonus_recruit_ids"] as Array).append(bonus_recruit)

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
	_run_state["selected_node_id"] = ""
	_run_state["current_node_id"] = ""

func _record_casualty(unit_id: String, floor: int) -> void:
	# Dedup: don't record the same unit+floor combination twice
	for raw in _persistent_state.get("gravestones", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var existing: Dictionary = raw
		if String(existing.get("unit_id", "")) == unit_id and int(existing.get("floor", -1)) == floor:
			return

	if _unit_catalog.is_empty():
		_unit_catalog = UnitDataCsvLoader.load_units(UNIT_DATA_CSV)

	var state := _get_party_unit_state(unit_id)
	var bonus_skills: Array = (state.get("bonus_skill_ids", []) as Array).duplicate()
	var stat_bonus: Dictionary = state.get("stat_bonus", {})
	var stat_upgrades: Array = stat_bonus.keys()

	var class_id := ""
	var display_name := unit_id
	var party_data := get_party_unit_data()
	if party_data.has(unit_id):
		var fallen_unit = party_data[unit_id]
		class_id = String(fallen_unit.class_id).strip_edges().to_lower()
		display_name = String(fallen_unit.get_display_name())

	# Derive achievement tags from how this unit was developed throughout the run
	var achievements: Array[String] = []
	if floor >= 3:
		achievements.append("veteran")       # survived deep into the tower
	if bonus_skills.size() >= 2:
		achievements.append("specialist")    # mastered multiple extra skills
	if stat_upgrades.size() >= 3:
		achievements.append("hardened")      # improved across many stats
	if bonus_skills.size() >= 1 and stat_upgrades.size() >= 1:
		achievements.append("well_rounded")  # grew both skills and stats

	var grave_id := "%s_f%d_%d" % [unit_id, floor, _rng.randi() % 9000 + 1000]
	var record := {
		"grave_id": grave_id,
		"unit_id": unit_id,
		"name": display_name,
		"class_id": class_id,
		"floor": floor,
		"bonus_skill_ids": bonus_skills,
		"stat_upgrades": stat_upgrades,
		"achievements": achievements,
	}
	var buff := _derive_gravestone_buff(record)
	record["buff"] = buff
	record["buff_title_key"] = String(buff.get("title_key", ""))
	record["buff_desc_key"] = String(buff.get("desc_key", ""))
	# Auto-place into an open cemetery slot; player must choose when cemetery is full
	record["in_cemetery"] = get_cemetery_count() < get_cemetery_capacity()

	(_persistent_state["gravestones"] as Array).append(record)
	(_run_state["casualty_records"] as Array).append({"unit_id": unit_id, "floor": floor})

# Derive what buff a fallen hero leaves based on their class, skills, and achievements.
# Rules in gravestone_buff_rules are checked in order; first match wins.
func _derive_gravestone_buff(record: Dictionary) -> Dictionary:
	var class_id := String(record.get("class_id", "")).strip_edges().to_lower()
	var bonus_skills: Array = record.get("bonus_skill_ids", [])
	var achievements: Array = record.get("achievements", [])
	for raw_rule in _mode_data.get("gravestone_buff_rules", []):
		if typeof(raw_rule) != TYPE_DICTIONARY:
			continue
		var rule: Dictionary = raw_rule
		if _gravestone_rule_matches(rule, class_id, bonus_skills, achievements):
			var buff := (rule.get("buff", {}) as Dictionary).duplicate(true)
			buff["title_key"] = String(rule.get("title_key", ""))
			buff["desc_key"] = String(rule.get("desc_key", ""))
			return buff
	return {
		"type": "party_stat",
		"stat": "attack",
		"amount": 1,
		"title_key": "roguelite.grave_buff.default.title",
		"desc_key": "roguelite.grave_buff.default.desc",
	}

func _gravestone_rule_matches(rule: Dictionary, class_id: String, skills: Array, achievements: Array) -> bool:
	var req_class := String(rule.get("class_id", ""))
	if req_class != "" and req_class != class_id:
		return false
	var req_achievement := String(rule.get("achievement", ""))
	if req_achievement != "" and not achievements.has(req_achievement):
		return false
	var req_min_skills := int(rule.get("min_skills", 0))
	if req_min_skills > 0 and skills.size() < req_min_skills:
		return false
	return true

# Apply every active cemetery gravestone's buff to the new run.
# Called once at the start of each run, after the party is set.
func _apply_cemetery_buffs() -> void:
	_run_state["cemetery_recruit_bonus"] = 0
	if _unit_catalog.is_empty():
		_unit_catalog = UnitDataCsvLoader.load_units(UNIT_DATA_CSV)
	for raw in _persistent_state.get("gravestones", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var g: Dictionary = raw
		if not bool(g.get("in_cemetery", false)):
			continue
		var buff: Dictionary = g.get("buff", {})
		var buff_type := String(buff.get("type", ""))
		var amount := int(buff.get("amount", 0))
		match buff_type:
			"supplies":
				_run_state["supplies"] = int(_run_state.get("supplies", 0)) + amount
			"party_stat":
				var stat := String(buff.get("stat", ""))
				if stat != "":
					for unit_id in get_party_unit_ids():
						_merge_stat_bonus(unit_id, {stat: amount})
			"class_stat":
				var stat := String(buff.get("stat", ""))
				var target_class := String(buff.get("class_id", "")).to_lower()
				var buffamt := amount
				if stat != "" and target_class != "":
					for unit_id in get_party_unit_ids():
						if _unit_catalog.has(unit_id) and String(_unit_catalog[unit_id].class_id).to_lower() == target_class:
							_merge_stat_bonus(unit_id, {stat: buffamt})
			"bag_item":
				var item_id := String(buff.get("item_id", "")).strip_edges().to_lower()
				if item_id != "" and EventBus != null and EventBus.has_method("add_party_shared_bag_item"):
					EventBus.add_party_shared_bag_item(item_id)
			"recruit_slot":
				_run_state["cemetery_recruit_bonus"] = int(_run_state.get("cemetery_recruit_bonus", 0)) + amount

func _refresh_recruit_candidates() -> void:
	var desired := int(_mode_data.get("recruit_candidates_per_town", 3)) + int(_run_state.get("cemetery_recruit_bonus", 0))
	var current: Array = _run_state.get("recruit_candidates", [])
	var seen: Dictionary = {}
	var party_ids := get_party_unit_ids()
	var kept: Array = []
	for raw_candidate in current:
		if typeof(raw_candidate) != TYPE_DICTIONARY:
			continue
		var candidate: Dictionary = raw_candidate
		var unit_id := String(candidate.get("unit_id", "")).strip_edges().to_lower()
		if unit_id == "" or party_ids.has(unit_id) or seen.has(unit_id):
			continue
		seen[unit_id] = true
		kept.append(candidate.duplicate(true))

	for raw_bonus_id in _persistent_state.get("bonus_recruit_ids", []):
		if kept.size() >= desired:
			break
		var bonus_candidate := _generate_random_recruit_candidate(String(raw_bonus_id).strip_edges().to_lower())
		var bonus_unit_id := String(bonus_candidate.get("unit_id", ""))
		if bonus_unit_id == "" or seen.has(bonus_unit_id):
			continue
		seen[bonus_unit_id] = true
		kept.append(bonus_candidate)

	while kept.size() < desired:
		var generated := _generate_random_recruit_candidate("")
		var generated_id := String(generated.get("unit_id", ""))
		if generated_id == "" or seen.has(generated_id):
			continue
		seen[generated_id] = true
		kept.append(generated)

	_run_state["recruit_candidates"] = kept
	(_persistent_state["bonus_recruit_ids"] as Array).clear()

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
	var equip_names: Array[String] = []
	if unit_data.inventory != null:
		for eq in unit_data.inventory.get_equipped_data():
			if eq != null:
				equip_names.append(String(eq.get_display_name()))
	var background := _generate_recruit_background()
	var cost := _calculate_recruit_cost(unit_data, skill_names.size(), equip_names.size())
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
		"equipment_names": equip_names,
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
	for raw_node in _mode_data.get("nodes", []):
		if typeof(raw_node) != TYPE_DICTIONARY:
			continue
		var node: Dictionary = raw_node
		var node_id := String(node.get("id", ""))
		if completed.has(node_id):
			max_floor = maxi(max_floor, int(node.get("floor", 0)))
	var next_floor := max_floor + 1
	var accessible: Array[String] = []
	for raw_node in _mode_data.get("nodes", []):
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

func _find_node(node_id: String) -> Dictionary:
	for raw_node in _mode_data.get("nodes", []):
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

	unit_data.inventory = _build_runtime_recruit_inventory(profile)
	return unit_data

func _stat_roll(base_stats: Dictionary, variances: Dictionary, key: String, fallback: int) -> int:
	var base_value := int(base_stats.get(key, fallback))
	var variance := maxi(0, int(variances.get(key, 0)))
	if variance <= 0:
		return base_value
	return base_value + _rng.randi_range(-variance, variance)

func _build_runtime_recruit_inventory(profile: Dictionary) -> InventoryClass:
	var inventory := InventoryClass.new()
	var cfg := _random_recruit_config()
	var equip_cfg: Dictionary = profile.get("equipment", {})
	var mandatory_slots: Array = equip_cfg.get("mandatory_slots", cfg.get("mandatory_slots", ["right_hand"]))
	var slot_pools: Dictionary = equip_cfg.get("slot_pools", {})
	for slot_key_variant in slot_pools.keys():
		var slot_key := String(slot_key_variant)
		var pool_variant: Variant = slot_pools[slot_key_variant]
		if typeof(pool_variant) != TYPE_ARRAY:
			continue
		var pool: Array = pool_variant
		if pool.is_empty():
			continue
		var must_equip := mandatory_slots.has(slot_key)
		if not must_equip and _rng.randf() > 0.55:
			continue
		var selected_id := String(pool[_rng.randi_range(0, pool.size() - 1)]).strip_edges().to_lower()
		if selected_id == "":
			continue
		var eq_data = EquipmentDataCsvLoader.find_equipment(selected_id)
		if eq_data == null:
			continue
		inventory.add_item(selected_id)
		inventory.force_equip(selected_id, eq_data.equip_type)
	return inventory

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

func _calculate_recruit_cost(unit_data, skill_count: int, equipment_count: int) -> int:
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
	cost += float(equipment_count) * float(pricing.get("per_equipped_item", 2.2))
	var min_cost := int(pricing.get("min_cost", 12))
	return maxi(min_cost, int(round(cost)))

func _serialize_runtime_unit_data(unit_data) -> Dictionary:
	var skill_ids: Array[String] = []
	for skill in unit_data.skills:
		if skill != null:
			var resolved_skill_id := _resolve_skill_id_from_data(skill)
			if resolved_skill_id != "":
				skill_ids.append(resolved_skill_id)
	var inventory_items: Array[String] = []
	var equipped_slots: Dictionary = {}
	if unit_data.inventory != null:
		for item in unit_data.inventory.items:
			inventory_items.append(String(item).strip_edges().to_lower())
		equipped_slots = unit_data.inventory.get_equipped_slot_map()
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
		"inventory_items": inventory_items,
		"equipped_slots": equipped_slots,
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
	var inventory := InventoryClass.new()
	var raw_items: Variant = raw.get("inventory_items", [])
	if typeof(raw_items) == TYPE_ARRAY:
		for raw_item in raw_items:
			var item_id := String(raw_item).strip_edges().to_lower()
			if item_id != "":
				inventory.add_item(item_id)
	var raw_slots: Variant = raw.get("equipped_slots", {})
	if typeof(raw_slots) == TYPE_DICTIONARY:
		inventory.equipped_slots = (raw_slots as Dictionary).duplicate(true)
	unit_data.inventory = inventory
	return unit_data

func _class_name_for_unit(class_id: String) -> String:
	if class_id == "":
		return GameText.text("roguelite.unit.class_free", "Unassigned")
	return GameText.text("class.%s.name" % class_id, class_id.capitalize())

func _get_party_unit_state(unit_id: String) -> Dictionary:
	var states: Dictionary = _run_state.get("party_unit_states", {})
	if states.has(unit_id):
		return (states[unit_id] as Dictionary).duplicate(true)
	return _make_default_unit_state()

func _apply_state_to_unit_data(unit_data, state: Dictionary) -> void:
	var stat_bonus: Dictionary = state.get("stat_bonus", {})
	_apply_stat_bonus_to_unit_data(unit_data, stat_bonus)
	for raw_skill_id in state.get("bonus_skill_ids", []):
		var skill_id := String(raw_skill_id).strip_edges().to_lower()
		_append_skill_to_unit_data(unit_data, skill_id)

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
		unit_data.equipment_skills.append(skill)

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
		"cemetery_capacity": 5,
		"starting_party": [],
		"random_recruit_generation": {},
		"gravestone_buff_rules": [],
		"battle_profiles": {},
		"draft_entries": [],
		"relic_catalog": {},
		"nodes": [],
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

	var relics_path := String(sources.get("relics_csv", DEFAULT_RELICS_CSV_PATH)).strip_edges()
	out["relic_catalog"] = _load_relic_catalog_csv(relics_path)

	var gravestone_path := String(sources.get("gravestone_buff_rules_csv", DEFAULT_GRAVESTONE_RULES_CSV_PATH)).strip_edges()
	out["gravestone_buff_rules"] = _load_gravestone_rules_csv(gravestone_path)

	var nodes_path := String(sources.get("nodes_json", DEFAULT_NODES_PATH)).strip_edges()
	out["nodes"] = _load_nodes_json(nodes_path)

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
		"cemetery_capacity": int(config.cemetery_capacity),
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
			"enemy_unit_ids": _split_pipe_values(String(row.get("enemy_unit_ids", ""))),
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
			"grant_item":
				effect["item_id"] = String(row.get("item_id", "")).strip_edges()
			"grant_relic":
				effect["relic_id"] = String(row.get("relic_id", "")).strip_edges()
			"supplies":
				effect["amount"] = _to_int_or_default(String(row.get("supplies_amount", "")), 0)
		entries.append({
			"id": entry_id,
			"category": String(row.get("category", "")).strip_edges(),
			"title_key": String(row.get("title_key", "")).strip_edges(),
			"desc_key": String(row.get("desc_key", "")).strip_edges(),
			"effect": effect,
		})
	return entries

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

func _load_gravestone_rules_csv(path: String) -> Array[Dictionary]:
	var rules: Array[Dictionary] = []
	for row in _load_csv_rows(path):
		var rule_id := String(row.get("id", "")).strip_edges()
		if rule_id == "":
			continue
		var buff_type := String(row.get("buff_type", "")).strip_edges()
		var buff := {
			"type": buff_type,
			"amount": _to_int_or_default(String(row.get("buff_amount", "")), 0),
		}
		var buff_stat := String(row.get("buff_stat", "")).strip_edges()
		if buff_stat != "":
			buff["stat"] = buff_stat
		var buff_class_id := String(row.get("buff_class_id", "")).strip_edges()
		if buff_class_id != "":
			buff["class_id"] = buff_class_id
		var buff_item_id := String(row.get("buff_item_id", "")).strip_edges()
		if buff_item_id != "":
			buff["item_id"] = buff_item_id

		var rule := {
			"id": rule_id,
			"class_id": String(row.get("class_id", "")).strip_edges(),
			"achievement": String(row.get("achievement", "")).strip_edges(),
			"title_key": String(row.get("title_key", "")).strip_edges(),
			"desc_key": String(row.get("desc_key", "")).strip_edges(),
			"buff": buff,
		}
		var min_skills := _to_int_or_default(String(row.get("min_skills", "")), 0)
		if min_skills > 0:
			rule["min_skills"] = min_skills
		rules.append(rule)
	return rules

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
		"bonus_skill_ids": [],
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
		"relic_backpack": [],
		"selected_node_id": "",
		"current_node_id": "",
		"casualty_records": [],
		"cleared_floors": 0,
		"cemetery_recruit_bonus": 0,
		"runtime_units": {},
	}
