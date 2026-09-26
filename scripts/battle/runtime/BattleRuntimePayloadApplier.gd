class_name BattleRuntimePayloadApplier
extends RefCounted

static func consume_runtime_combat_init_payload(scene) -> void:
	scene._runtime_combat_init_payload.clear()
	if scene.EventBus == null or not scene.EventBus.has_method("consume_pending_combat_init_payload"):
		return
	var payload: Variant = scene.EventBus.consume_pending_combat_init_payload()
	if typeof(payload) != TYPE_DICTIONARY:
		return
	scene._runtime_combat_init_payload = payload

static func apply_runtime_party_unit_states(scene, raw_states: Variant) -> void:
	if typeof(raw_states) != TYPE_DICTIONARY:
		return
	for unit_id_variant in raw_states.keys():
		var unit_id := String(unit_id_variant).strip_edges().to_lower()
		if unit_id.is_empty() or not scene._unit_data_by_id.has(unit_id):
			continue
		var state_raw: Variant = raw_states[unit_id_variant]
		if typeof(state_raw) != TYPE_DICTIONARY:
			continue
		var original: UnitData = scene._unit_data_by_id[unit_id]
		if original == null:
			continue
		var copy: UnitData = original.duplicate(true)
		var state: Dictionary = state_raw
		var stat_bonus: Dictionary = state.get("stat_bonus", {})
		copy.max_hp += int(stat_bonus.get("max_hp", 0))
		copy.attack += int(stat_bonus.get("attack", 0))
		copy.defense += int(stat_bonus.get("defense", 0))
		copy.move_range += int(stat_bonus.get("move_range", 0))
		copy.speed += int(stat_bonus.get("speed", 0))
		copy.str_stat += int(stat_bonus.get("str", 0))
		copy.dex_stat += int(stat_bonus.get("dex", 0))
		copy.con_stat += int(stat_bonus.get("con", 0))
		copy.int_stat += int(stat_bonus.get("int", 0))
		copy.wis_stat += int(stat_bonus.get("wis", 0))
		copy.cha_stat += int(stat_bonus.get("cha", 0))
		var bonus_skill_ids: Variant = state.get("bonus_skill_ids", [])
		if typeof(bonus_skill_ids) == TYPE_ARRAY:
			copy.skills.clear()
			var seen_skill_keys: Dictionary = {}
			for raw_skill_id in bonus_skill_ids:
				var skill_id := String(raw_skill_id).strip_edges().to_lower()
				if skill_id == "":
					continue
				var skill = scene.SkillDataCsvLoader.load_skill(skill_id)
				if skill == null:
					continue
				_apply_skill_mutations(scene, skill, skill_id, state)
				var skill_key := String(skill.skill_name_key).strip_edges().to_lower()
				if skill_key != "" and seen_skill_keys.has(skill_key):
					continue
				if skill_key != "":
					seen_skill_keys[skill_key] = true
				copy.skills.append(skill)
		scene._unit_data_by_id[unit_id] = copy

static func inject_runtime_unit_data(scene, raw_units: Variant) -> void:
	if typeof(raw_units) != TYPE_DICTIONARY:
		return
	for unit_id_variant in raw_units.keys():
		var unit_id := String(unit_id_variant).strip_edges().to_lower()
		if unit_id == "":
			continue
		var raw_data: Variant = raw_units[unit_id_variant]
		if typeof(raw_data) != TYPE_DICTIONARY:
			continue
		var unit_data: UnitData = deserialize_runtime_unit_data(scene, raw_data as Dictionary)
		if unit_data != null:
			scene._unit_data_by_id[unit_id] = unit_data

static func _apply_skill_mutations(scene, skill, skill_id: String, state: Dictionary) -> void:
	if skill == null or scene == null:
		return
	var run = scene.get_node_or_null("/root/RogueliteRun")
	if run == null or not run.has_method("apply_skill_mutations_to_runtime_skill"):
		return
	run.apply_skill_mutations_to_runtime_skill(skill, skill_id, state)

static func deserialize_runtime_unit_data(scene, raw: Dictionary):
	var unit_data := UnitData.new()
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
			var skill = scene.SkillDataCsvLoader.load_skill(skill_id)
			if skill != null:
				unit_data.skills.append(skill)
	return unit_data

static func apply_runtime_combat_init_payload(scene) -> void:
	if scene._runtime_combat_init_payload.is_empty():
		return
	apply_runtime_ai_difficulty(scene, String(scene._runtime_combat_init_payload.get("roguelite_battle_difficulty", "normal")))
	apply_runtime_party_current_hp(scene, scene._runtime_combat_init_payload.get("player_unit_states", {}))
	apply_runtime_surfaces(scene, scene._runtime_combat_init_payload.get("preplaced_surfaces", []))
	apply_runtime_unit_modifiers(scene, scene._runtime_combat_init_payload.get("initial_unit_modifiers", []))
	apply_runtime_player_ap_bonus(scene, int(scene._runtime_combat_init_payload.get("player_ap_bonus", 0)))
	var note := String(scene._runtime_combat_init_payload.get("note", "")).strip_edges()
	if not note.is_empty():
		print("[CombatInit] %s" % note)

static func apply_runtime_party_current_hp(scene, raw_states: Variant) -> void:
	if typeof(raw_states) != TYPE_DICTIONARY or scene == null or not ("units_layer" in scene):
		return
	var states: Dictionary = raw_states
	for unit in scene.units_layer.get_children():
		if unit == null or not is_instance_valid(unit) or unit.data == null or int(unit.data.team) != 0 or not unit.has_meta("unit_id"):
			continue
		var unit_id := String(unit.get_meta("unit_id", "")).strip_edges().to_lower()
		if unit_id == "" or not states.has(unit_id) or typeof(states[unit_id]) != TYPE_DICTIONARY:
			continue
		var saved_hp := int((states[unit_id] as Dictionary).get("current_hp", -1))
		if saved_hp >= 0:
			unit.current_hp = clampi(saved_hp, 1, int(unit.data.get_effective_max_hp()))
			unit.heal(0)

static func apply_runtime_ai_difficulty(scene, difficulty_id: String) -> void:
	if scene == null or not ("battle_manager" in scene) or scene.battle_manager == null:
		return
	var normalized := difficulty_id.strip_edges().to_lower()
	match normalized:
		"elite":
			normalized = "hard"
		"boss":
			normalized = "challenge"
		"fallback", "":
			normalized = "normal"
	scene.battle_manager.ai_difficulty_id = normalized

static func apply_runtime_surfaces(scene, raw_surfaces: Variant) -> void:
	if typeof(raw_surfaces) != TYPE_ARRAY:
		return
	var applied := 0
	for placement_raw in raw_surfaces:
		if typeof(placement_raw) != TYPE_DICTIONARY:
			continue
		var placement: Dictionary = placement_raw
		var surface_id := String(placement.get("surface_id", "")).strip_edges()
		if surface_id.is_empty():
			continue
		var cell := parse_payload_cell(placement.get("cell", null))
		if not scene._grid().is_valid_cell(cell):
			continue
		var duration_rounds := int(placement.get("duration_rounds", -1))
		scene._grid().set_cell_surface(cell, surface_id, true, duration_rounds)
		applied += 1
	if applied > 0:
		scene._grid().draw_base_map()
		print("[CombatInit] Applied %d preplaced surfaces" % applied)

static func apply_runtime_unit_modifiers(scene, raw_modifiers: Variant) -> void:
	if typeof(raw_modifiers) != TYPE_ARRAY:
		return
	for modifier_raw in raw_modifiers:
		if typeof(modifier_raw) != TYPE_DICTIONARY:
			continue
		apply_runtime_unit_modifier(scene, modifier_raw)

static func apply_runtime_unit_modifier(scene, modifier: Dictionary) -> void:
	var team := int(modifier.get("team", 1))
	var max_targets := int(modifier.get("max_targets", -1))
	var hp_delta := int(modifier.get("hp_delta", 0))
	var ap_delta := int(modifier.get("ap_delta", 0))
	var wet_rounds := int(modifier.get("wet_rounds", 0))
	var status_text := String(modifier.get("status_text", "")).strip_edges()

	var candidates: Array = []
	for child in scene.units_layer.get_children():
		if child == null or not is_instance_valid(child):
			continue
		if not child.is_alive:
			continue
		if child.data == null or int(child.data.team) != team:
			continue
		candidates.append(child)

	if candidates.is_empty():
		return

	var affected := 0
	for unit in candidates:
		if max_targets >= 0 and affected >= max_targets:
			break
		apply_unit_runtime_delta(scene, unit, hp_delta, ap_delta, wet_rounds, status_text)
		affected += 1

static func apply_unit_runtime_delta(scene, unit, hp_delta: int, ap_delta: int, wet_rounds: int, status_text: String) -> void:
	if hp_delta < 0:
		unit.take_damage(abs(hp_delta), false)
	elif hp_delta > 0:
		unit.heal(hp_delta)

	if ap_delta != 0:
		var old_ap: int = unit.current_ap
		unit.current_ap = clampi(unit.current_ap + ap_delta, 0, int(unit.data.max_ap))
		scene.EventBus.unit_ap_changed.emit(unit, old_ap, unit.current_ap)
		if unit.has_method("_update_ap_label"):
			unit._update_ap_label()

	if wet_rounds > 0:
		unit.wet_rounds = maxi(unit.wet_rounds, wet_rounds)
		if unit.has_method("_update_status_icons"):
			unit._update_status_icons()

	if not status_text.is_empty() and unit.has_method("show_status_text"):
		unit.show_status_text(status_text)

static func apply_runtime_player_ap_bonus(scene, ap_bonus: int) -> void:
	if ap_bonus <= 0:
		return
	var granted := 0
	for child in scene.units_layer.get_children():
		if child == null or not is_instance_valid(child):
			continue
		if child.data == null or int(child.data.team) != 0:
			continue
		var old_ap: int = child.current_ap
		child.current_ap = clampi(child.current_ap + ap_bonus, 0, int(child.data.max_ap))
		scene.EventBus.unit_ap_changed.emit(child, old_ap, child.current_ap)
		if child.has_method("_update_ap_label"):
			child._update_ap_label()
		granted += 1
	if granted > 0:
		print("[CombatInit] Granted +%d AP to %d player units" % [ap_bonus, granted])

static func parse_payload_cell(raw_cell: Variant) -> Vector2i:
	if typeof(raw_cell) == TYPE_VECTOR2I:
		return raw_cell
	if typeof(raw_cell) == TYPE_ARRAY:
		var arr: Array = raw_cell
		if arr.size() >= 2:
			return Vector2i(int(arr[0]), int(arr[1]))
	if typeof(raw_cell) == TYPE_DICTIONARY:
		var dict: Dictionary = raw_cell
		return Vector2i(int(dict.get("x", 0)), int(dict.get("y", 0)))
	return Vector2i(-9999, -9999)
