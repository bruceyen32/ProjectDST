extends RefCounted

const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")
const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")
const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")
const StealthSystem = preload("res://scripts/battle/StealthSystem.gd")

static func _grid(manager):
	return manager.hex_grid if "hex_grid" in manager and manager.hex_grid != null else manager.iso_grid

# ═══════════════════════════════════════════════════════════════
#  被動技能讀取
# ═══════════════════════════════════════════════════════════════

static func refresh_team_passives_from_run_state(manager) -> void:
	manager._team_passive_ids.clear()
	var run = manager.get_node_or_null("/root/RogueliteRun")
	if run == null:
		return
	if run.has_method("get_selected_passive_ids"):
		var ids_variant: Variant = run.get_selected_passive_ids()
		if typeof(ids_variant) == TYPE_ARRAY:
			for raw_id in ids_variant:
				var passive_id := String(raw_id).strip_edges().to_lower()
				if passive_id != "":
					manager._team_passive_ids.append(passive_id)
		return
	if run.has_method("get_selected_passive_rows"):
		var rows_variant: Variant = run.get_selected_passive_rows()
		if typeof(rows_variant) != TYPE_ARRAY:
			return
		for raw_row in rows_variant:
			if typeof(raw_row) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = raw_row
			var passive_id := String(row.get("id", "")).strip_edges().to_lower()
			if passive_id != "":
				manager._team_passive_ids.append(passive_id)

static func count_team_passive(manager, passive_id: String) -> int:
	var target_id := passive_id.strip_edges().to_lower()
	if target_id == "":
		return 0
	var count := 0
	for picked_id in manager._team_passive_ids:
		if String(picked_id).strip_edges().to_lower() == target_id:
			count += 1
	return count

static func get_class_passive_ids(manager, unit) -> Array[String]:
	var result: Array[String] = []
	if unit == null or not is_instance_valid(unit) or not unit.has_meta("unit_id"):
		return result
	var run = manager.get_node_or_null("/root/RogueliteRun")
	if run == null or not run.has_method("get_class_passive_ids_for_unit"):
		return result
	var raw_ids: Variant = run.get_class_passive_ids_for_unit(String(unit.get_meta("unit_id", "")))
	if typeof(raw_ids) != TYPE_ARRAY:
		return result
	for raw_id in raw_ids:
		var passive_id := String(raw_id).strip_edges().to_lower()
		if passive_id != "":
			result.append(passive_id)
	return result

static func has_class_passive(manager, unit, passive_id: String) -> bool:
	return get_class_passive_ids(manager, unit).has(passive_id.strip_edges().to_lower())

static func _show_class_passive_feedback(manager, unit, once_key: String, text: String, color: Color) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	var key := "%s_%s_%s" % [once_key, unit.get_instance_id(), int(manager.round_number)]
	if bool(manager._skill_runtime_context.get(key, false)):
		return
	manager._skill_runtime_context[key] = true
	unit.show_status_text(text, color)
	if "EventBus" in manager and manager.EventBus != null and manager.EventBus.has_method("emit_build_feedback"):
		manager.EventBus.emit_build_feedback({
			"ability_id": once_key,
			"owner_id": String(unit.get_meta("unit_id", "")),
			"text": text,
			"round": int(manager.round_number),
		})

static func skill_has_tag(skill, tag: String) -> bool:
	if skill == null:
		return false
	var tags := SkillDataCsvLoader.get_skill_tags_from_skill(skill)
	for raw_tag in tags:
		if String(raw_tag).strip_edges() == tag:
			return true
	return false

static func skill_has_any_tag(skill, tags: Array[String]) -> bool:
	for tag in tags:
		if skill_has_tag(skill, tag):
			return true
	return false

static func skill_has_mutation(skill, mutation_id: String) -> bool:
	if skill == null or not skill.has_meta("roguelite_mutation_ids"):
		return false
	var raw_ids: Variant = skill.get_meta("roguelite_mutation_ids", [])
	if typeof(raw_ids) != TYPE_ARRAY:
		return false
	return (raw_ids as Array).has(mutation_id)

static func count_adjacent_hostiles(manager, unit) -> int:
	if manager == null or unit == null or not is_instance_valid(unit) or unit.data == null:
		return 0
	var count := 0
	for cell in _grid(manager).get_neighbors(unit.grid_pos):
		var other = _grid(manager).get_unit_on_cell(cell)
		if other != null and is_instance_valid(other) and other.is_alive and other.data != null \
				and other.data.team != unit.data.team:
			count += 1
	return count

static func apply_incoming_damage_modifiers(manager, target, damage: int) -> int:
	if damage <= 0 or target == null or not is_instance_valid(target):
		return maxi(0, damage)
	if has_class_passive(manager, target, "p0_warrior_last_line") and count_adjacent_hostiles(manager, target) >= 2:
		_show_class_passive_feedback(manager, target, "p0_warrior_last_line", GameText.text("roguelite.passive.feedback.last_line", "Last Line: -20% Damage"), Color(0.62, 0.76, 0.94, 1.0))
		return maxi(0, int(ceil(float(damage) * 0.8)))
	return maxi(0, damage)

static func on_unit_turn_started(manager, unit) -> void:
	if unit == null or not is_instance_valid(unit) or not unit.is_alive:
		return
	if has_class_passive(manager, unit, "p0_warrior_last_line") and count_adjacent_hostiles(manager, unit) >= 2:
		unit.movement_buffer -= maxi(1, int(unit.data.move_rate))
		_show_class_passive_feedback(manager, unit, "p0_warrior_last_line_move", GameText.text("roguelite.passive.feedback.last_line_move", "Last Line: Movement +1 AP"), Color(0.68, 0.72, 0.82, 1.0))

# ═══════════════════════════════════════════════════════════════
#  被動效果計算
# ═══════════════════════════════════════════════════════════════

static func get_effective_knockback_force(manager, skill, caster = null) -> int:
	if skill == null:
		return 0
	var base_force := int(skill.knockback_force)
	if base_force == 0:
		return 0
	if not skill_has_tag(skill, manager.TAG_DISPLACE):
		return base_force
	var extension := count_team_passive(manager, manager.PASSIVE_SHOVE_EXTENSION)
	var effective_force: int = base_force + sign(base_force) * extension
	if caster != null and is_instance_valid(caster) \
			and int(manager._skill_runtime_context.get("p0_warrior_momentum_actor", 0)) == caster.get_instance_id():
		effective_force += sign(base_force)
		manager._skill_runtime_context.erase("p0_warrior_momentum_actor")
		_show_class_passive_feedback(manager, caster, "p0_warrior_momentum", GameText.text("roguelite.passive.feedback.momentum", "Momentum +1 Push"), Color(1.0, 0.76, 0.32, 1.0))
	return effective_force

static func get_effective_area_bonus(manager, skill) -> int:
	if count_team_passive(manager, manager.PASSIVE_AREA_SURGE) <= 0:
		return 0
	if skill == null:
		return 0
	if skill_has_tag(skill, manager.TAG_AOE):
		return count_team_passive(manager, manager.PASSIVE_AREA_SURGE)
	# Front sweep is treated as area-like for passive area expansion.
	if skill.effect_pattern == SkillData.EffectPattern.FRONT_SWEEP_3:
		return count_team_passive(manager, manager.PASSIVE_AREA_SURGE)
	return 0

static func get_effective_skill_range(manager, skill, caster = null) -> int:
	if skill == null:
		return 0
	var bonus := get_effective_range_bonus(manager, skill)
	if caster != null and is_instance_valid(caster) \
			and has_class_passive(manager, caster, "p0_mage_conductor_relay") \
			and int(manager._skill_runtime_context.get("p0_mage_conductor_relay_actor", 0)) == caster.get_instance_id() \
			and skill_has_any_tag(skill, ["[fire]", "[ice]"]):
		bonus += 1
	return int(skill.range) + bonus

static func get_effective_range_bonus(manager, skill) -> int:
	var passive_count := count_team_passive(manager, manager.PASSIVE_REACH_EXTEND)
	if passive_count <= 0:
		return 0
	if not skill_has_any_tag(skill, [manager.TAG_RANGED, manager.TAG_PROJECTILE]):
		return 0
	return passive_count

static func get_skill_damage_bonus_percent(manager, skill, target) -> int:
	if skill == null or target == null or not is_instance_valid(target) or not target.is_alive:
		return 0
	var bonus_percent := 0
	if skill_has_mutation(skill, "fireball_hot_core") \
			and StatusSystem.get_status_rounds(manager._burning_rounds_by_unit, target) > 0:
		bonus_percent += 30
	if skill_has_mutation(skill, "thunder_focus") \
			and String(_grid(manager).get_cell_surface_id(target.grid_pos)) in ["water", "electrified_water"]:
		bonus_percent += 30
	var pin_punish_count := count_team_passive(manager, manager.PASSIVE_PIN_PUNISH)
	if pin_punish_count > 0 and StatusSystem.get_status_rounds(manager._root_rounds_by_unit, target) > 0:
		bonus_percent += pin_punish_count * manager._get_mage_tuning_int("pin_punish", "damage_bonus_percent_per_stack", 20)
	var breach_strike_count := count_team_passive(manager, manager.PASSIVE_BREACH_STRIKE)
	if breach_strike_count > 0 and StatusSystem.get_status_rounds(manager._armor_break_rounds_by_unit, target) > 0:
		bonus_percent += breach_strike_count * manager._get_mage_tuning_int("breach_strike", "damage_bonus_percent_per_stack", 20)
	if count_team_passive(manager, "passive_stagger_pursuit") > 0 \
			and StatusSystem.get_status_rounds(manager._off_balance_rounds_by_unit, target) > 0:
		bonus_percent += 15
	if count_team_passive(manager, "passive_frozen_sentence") > 0 \
			and StatusSystem.get_status_rounds(manager._frozen_rounds_by_unit, target) > 0:
		bonus_percent += 25
	if count_team_passive(manager, "passive_high_ground_pressure") > 0 and skill != null:
		var attacker = manager._skill_runtime_context.get("passive_damage_attacker", null)
		if attacker != null and is_instance_valid(attacker) \
				and _grid(manager).get_cell_height(attacker.grid_pos) >= _grid(manager).get_cell_height(target.grid_pos) + 2:
			bonus_percent += 20
	if _has_vulnerable_target(manager, target):
		bonus_percent += 20
	if bool(manager._skill_runtime_context.get("passive_execution_relay_ready", false)):
		bonus_percent += 20
	var dash_ambush_actor_id := int(manager._skill_runtime_context.get("passive_dash_ambush_actor_id", 0))
	var current_attacker = manager._skill_runtime_context.get("passive_damage_attacker", null)
	if current_attacker != null and is_instance_valid(current_attacker) \
			and has_class_passive(manager, current_attacker, "p0_mage_firefoot") \
			and _grid(manager).get_cell_surface_id(current_attacker.grid_pos) == "fire" \
			and skill_has_tag(skill, "[fire]"):
		bonus_percent += 25
		_show_class_passive_feedback(manager, current_attacker, "p0_mage_firefoot", GameText.text("roguelite.passive.feedback.firefoot", "Firefoot +25%"), Color(1.0, 0.58, 0.2, 1.0))
	if current_attacker != null and is_instance_valid(current_attacker) \
			and has_class_passive(manager, current_attacker, "p0_mage_frostkindle") \
			and skill_has_tag(skill, "[fire]") \
			and int(manager._skill_runtime_context.get("p0_mage_frostkindle_actor", 0)) == current_attacker.get_instance_id():
		bonus_percent += 20
		manager._skill_runtime_context.erase("p0_mage_frostkindle_actor")
		_show_class_passive_feedback(manager, current_attacker, "p0_mage_frostkindle", "Frostkindle +20%", Color(0.7, 0.84, 1.0, 1.0))
	if current_attacker != null and is_instance_valid(current_attacker) \
			and current_attacker.data != null \
			and has_class_passive(manager, current_attacker, "p0_mage_volatile_vow") \
			and skill_has_tag(skill, "[fire]") \
			and current_attacker.current_hp * 2 < current_attacker.data.get_effective_max_hp():
		bonus_percent += 30
		_show_class_passive_feedback(manager, current_attacker, "p0_mage_volatile_vow", "Volatile Vow +30%", Color(1.0, 0.36, 0.16, 1.0))
	if current_attacker != null and is_instance_valid(current_attacker) \
			and has_class_passive(manager, current_attacker, "p0_shaman_highground_aim") \
			and skill_has_any_tag(skill, ["[ranged]", "[projectile]"]) \
			and _grid(manager).get_cell_height(current_attacker.grid_pos) >= _grid(manager).get_cell_height(target.grid_pos) + 1:
		bonus_percent += 20
		_show_class_passive_feedback(manager, current_attacker, "p0_shaman_highground_aim", GameText.text("roguelite.passive.feedback.highground_aim", "Highground Aim +20%"), Color(0.73, 0.86, 0.48, 1.0))
	if dash_ambush_actor_id != 0 and current_attacker != null and is_instance_valid(current_attacker) \
			and current_attacker.get_instance_id() == dash_ambush_actor_id \
			and skill_has_any_tag(skill, ["[melee]", "[backstab]"]):
		bonus_percent += 20
	return bonus_percent

static func before_skill_damage(manager, attacker) -> void:
	manager._skill_runtime_context["passive_damage_attacker"] = attacker

static func after_skill_damage(manager, attacker, target, skill, dealt_damage: int) -> void:
	if target == null or not is_instance_valid(target) or dealt_damage <= 0:
		return
	if skill != null and skill_has_tag(skill, "[backstab]") and count_team_passive(manager, "passive_shadow_mark") > 0:
		var vulnerable: Dictionary = manager._skill_runtime_context.get("passive_vulnerable_by_unit", {})
		vulnerable[target.get_instance_id()] = int(manager.round_number) + 1
		manager._skill_runtime_context["passive_vulnerable_by_unit"] = vulnerable
		target.show_status_text("Vulnerable", Color(0.9, 0.62, 1.0, 1.0))
	if StatusSystem.get_status_rounds(manager._burning_rounds_by_unit, target) > 0 and count_team_passive(manager, "passive_ember_spread") > 0:
		_spread_ember(manager, target)
	if attacker != null and is_instance_valid(attacker) and skill != null \
			and has_class_passive(manager, attacker, "p0_mage_ember_cycle") \
			and skill_has_tag(skill, "[fire]") \
			and StatusSystem.get_status_rounds(manager._burning_rounds_by_unit, target) > 0:
		manager._skill_runtime_context["p0_mage_ember_cycle_actor"] = attacker.get_instance_id()
	if attacker != null and is_instance_valid(attacker) and skill != null \
			and has_class_passive(manager, attacker, "p0_mage_frostkindle") \
			and skill_has_tag(skill, "[ice]"):
		manager._skill_runtime_context["p0_mage_frostkindle_actor"] = attacker.get_instance_id()
	if attacker != null and is_instance_valid(attacker) and skill != null \
			and has_class_passive(manager, attacker, "p0_rogue_sidecut") \
			and skill_has_tag(skill, "[backstab]") and target.data != null and attacker.data != null \
			and target.data.team != attacker.data.team:
		StatusSystem.apply_off_balance(manager, target)
		target.show_status_text(GameText.text("roguelite.passive.feedback.sidecut", "Sidecut: Off Balance"), Color(0.78, 0.62, 1.0, 1.0))
		_show_class_passive_feedback(manager, attacker, "p0_rogue_sidecut", GameText.text("roguelite.passive.feedback.sidecut", "Sidecut: Off Balance"), Color(0.78, 0.62, 1.0, 1.0))
	if skill_has_mutation(skill, "shoulder_heavy_impact") or skill_has_mutation(skill, "frost_sharp_crystal"):
		StatusSystem.apply_status_rounds(manager._root_rounds_by_unit, target, 1)
		target.show_status_text(GameText.text("roguelite.mutation.feedback.root", "Mutation: Root"), Color(0.72, 0.82, 1.0, 1.0))
	if skill_has_mutation(skill, "shock_deep_fault") or skill_has_mutation(skill, "gale_swift_current"):
		StatusSystem.apply_off_balance(manager, target)
		target.show_status_text(GameText.text("roguelite.mutation.feedback.off_balance", "Mutation: Off Balance"), Color(0.82, 0.75, 0.48, 1.0))
	if attacker != null and is_instance_valid(attacker) and skill != null \
			and has_class_passive(manager, attacker, "p0_rogue_afterimage") \
			and skill_has_tag(skill, "[backstab]") \
			and StealthSystem.is_stealthed(manager, attacker):
		manager._skill_runtime_context["p0_rogue_afterimage_actor"] = attacker.get_instance_id()
	if attacker != null and is_instance_valid(attacker) and skill != null \
			and has_class_passive(manager, attacker, "p0_warrior_guarded_charge") \
			and String(skill.skill_name_key) == "skill.warrior_shoulder_charge.name" \
			and StatusSystem.get_status_rounds(manager._guard_rounds_by_unit, attacker) > 0:
		StatusSystem.apply_status_rounds(manager._guard_rounds_by_unit, attacker, 1)
		_show_class_passive_feedback(manager, attacker, "p0_warrior_guarded_charge", GameText.text("roguelite.passive.feedback.guarded_charge", "Guarded Charge: Guard"), Color(0.55, 0.78, 1.0, 1.0))
	if attacker != null and is_instance_valid(attacker) \
			and has_class_passive(manager, attacker, "p0_warrior_crackdown") \
			and StatusSystem.get_status_rounds(manager._off_balance_rounds_by_unit, target) > 0:
		manager._skill_runtime_context["p0_warrior_crackdown_actor"] = attacker.get_instance_id()
	if bool(manager._skill_runtime_context.get("passive_execution_relay_ready", false)):
		manager._skill_runtime_context.erase("passive_execution_relay_ready")
	if int(manager._skill_runtime_context.get("passive_dash_ambush_actor_id", 0)) == attacker.get_instance_id():
		manager._skill_runtime_context.erase("passive_dash_ambush_actor_id")
	if not target.is_alive and attacker != null and is_instance_valid(attacker) and skill != null \
			and has_class_passive(manager, attacker, "p0_rogue_clean_exit") \
			and skill_has_tag(skill, "[backstab]"):
		attacker.movement_buffer += maxi(1, int(attacker.data.move_rate))
		_show_class_passive_feedback(manager, attacker, "p0_rogue_clean_exit", GameText.text("roguelite.passive.feedback.clean_exit", "Clean Exit: Free Move"), Color(0.72, 0.58, 1.0, 1.0))
	if not target.is_alive and attacker != null and is_instance_valid(attacker) \
			and skill_has_mutation(skill, "ambush_quiet_kill"):
		manager._skill_runtime_context["mutation_ambush_quiet_kill_actor"] = attacker.get_instance_id()
	if target.is_alive or skill == null or not skill_has_any_tag(skill, ["[execute]", "[slay]"]):
		return
	if count_team_passive(manager, "passive_execution_siphon") > 0 and attacker != null and is_instance_valid(attacker) and attacker.is_alive:
		attacker.heal(6)
	if count_team_passive(manager, "passive_execution_relay") > 0 \
			and int(manager._skill_runtime_context.get("passive_execution_relay_round", -1)) != int(manager.round_number):
		manager._skill_runtime_context["passive_execution_relay_round"] = int(manager.round_number)
		manager._skill_runtime_context["passive_execution_relay_ready"] = true

static func after_skill_cooldown_applied(manager, caster, skill) -> void:
	if caster == null or not is_instance_valid(caster) or skill == null:
		return
	if skill_has_mutation(skill, "roar_rapid_call"):
		StatusSystem.apply_status_rounds(manager._guard_rounds_by_unit, caster, 1)
		caster.show_status_text(GameText.text("roguelite.mutation.feedback.guard", "Mutation: Guard"), Color(0.62, 0.87, 1.0, 1.0))
	if skill_has_mutation(skill, "stance_steady_guard"):
		StatusSystem.apply_status_rounds(manager._counter_rounds_by_unit, caster, 1)
		caster.show_status_text(GameText.text("roguelite.mutation.feedback.counter", "Mutation: Counter"), Color(1.0, 0.92, 0.55, 1.0))
	if skill_has_mutation(skill, "feint_light_step"):
		caster.movement_buffer += maxi(1, int(caster.data.move_rate))
		caster.show_status_text(GameText.text("roguelite.mutation.feedback.free_move", "Mutation: Free Move"), Color(0.72, 0.62, 1.0, 1.0))
	if skill_has_mutation(skill, "ambush_quiet_kill") \
			and int(manager._skill_runtime_context.get("mutation_ambush_quiet_kill_actor", 0)) == caster.get_instance_id():
		manager._skill_runtime_context.erase("mutation_ambush_quiet_kill_actor")
		if caster.has_method("reduce_skill_cooldown_by_key"):
			caster.reduce_skill_cooldown_by_key(String(skill.skill_name_key), 99)
			caster.show_status_text(GameText.text("roguelite.mutation.feedback.cooldown_reset", "Mutation: Cooldown Reset"), Color(0.82, 0.72, 1.0, 1.0))
	if int(manager._skill_runtime_context.get("p0_mage_ember_cycle_actor", 0)) == caster.get_instance_id() \
			and skill_has_tag(skill, "[fire]"):
		if caster.has_method("reduce_skill_cooldowns") and caster.reduce_skill_cooldowns(1) > 0:
			_show_class_passive_feedback(manager, caster, "p0_mage_ember_cycle", GameText.text("roguelite.passive.feedback.ember_cycle", "Ember Cycle -1 CD"), Color(1.0, 0.48, 0.18, 1.0))
		manager._skill_runtime_context.erase("p0_mage_ember_cycle_actor")
	if int(manager._skill_runtime_context.get("p0_warrior_crackdown_actor", 0)) == caster.get_instance_id() \
			and String(skill.skill_name_key) == "skill.warrior_challenge_roar.name":
		if caster.has_method("reduce_skill_cooldown_by_key") and caster.reduce_skill_cooldown_by_key("skill.warrior_challenge_roar.name", 1):
			_show_class_passive_feedback(manager, caster, "p0_warrior_crackdown", GameText.text("roguelite.passive.feedback.crackdown", "Crackdown -1 Roar CD"), Color(1.0, 0.72, 0.36, 1.0))
		manager._skill_runtime_context.erase("p0_warrior_crackdown_actor")
	if has_class_passive(manager, caster, "p0_mage_conductor_relay"):
		if skill_has_tag(skill, "[lightning]"):
			manager._skill_runtime_context["p0_mage_conductor_relay_actor"] = caster.get_instance_id()
		elif int(manager._skill_runtime_context.get("p0_mage_conductor_relay_actor", 0)) == caster.get_instance_id() \
				and skill_has_any_tag(skill, ["[fire]", "[ice]"]):
			manager._skill_runtime_context.erase("p0_mage_conductor_relay_actor")
	if int(manager._skill_runtime_context.get("p0_cleric_mercy_cycle_actor", 0)) == caster.get_instance_id() \
			and skill_has_tag(skill, "[heal]"):
		if caster.has_method("reduce_skill_cooldown_by_key") and caster.reduce_skill_cooldown_by_key(String(skill.skill_name_key), 1):
			_show_class_passive_feedback(manager, caster, "p0_cleric_mercy_cycle", GameText.text("roguelite.passive.feedback.mercy_cycle", "Mercy Cycle -1 CD"), Color(0.65, 0.9, 1.0, 1.0))
		manager._skill_runtime_context.erase("p0_cleric_mercy_cycle_actor")

static func _has_vulnerable_target(manager, target) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var vulnerable: Dictionary = manager._skill_runtime_context.get("passive_vulnerable_by_unit", {})
	var expiry_round := int(vulnerable.get(target.get_instance_id(), -1))
	if expiry_round < int(manager.round_number):
		vulnerable.erase(target.get_instance_id())
		manager._skill_runtime_context["passive_vulnerable_by_unit"] = vulnerable
		return false
	return true

static func _spread_ember(manager, target) -> void:
	var g = _grid(manager)
	for cell in g.get_neighbors(target.grid_pos):
		if not g.is_valid_cell(cell) or g.is_obstacle_cell(cell) or g.get_cell_surface_id(cell) != "none":
			continue
		g.set_cell_surface(cell, "fire", false, 2)
		break
	g.draw_base_map()

static func grant_dash_ambush(manager, unit) -> void:
	if count_team_passive(manager, "passive_dash_ambush") <= 0 or unit == null or not is_instance_valid(unit):
		return
	manager._skill_runtime_context["passive_dash_ambush_actor_id"] = unit.get_instance_id()

static func get_heal_bonus_percent(manager, caster) -> int:
	if caster == null or not is_instance_valid(caster) or count_team_passive(manager, "passive_sacred_mending") <= 0:
		return 0
	return 20 if _grid(manager).get_cell_surface_id(caster.grid_pos) == "holy" else 0

static func apply_tidal_shelter(manager, target, caster = null) -> void:
	if target == null or not is_instance_valid(target):
		return
	var team_passive_active := count_team_passive(manager, "passive_tidal_shelter") > 0
	var class_passive_active := caster != null and is_instance_valid(caster) \
		and has_class_passive(manager, caster, "p0_cleric_tideguard")
	if (team_passive_active or class_passive_active) and is_blessed_water_for_unit(manager, target):
		StatusSystem.apply_status_rounds(manager._guard_rounds_by_unit, target, 1)
		if class_passive_active:
			target.show_status_text(GameText.text("roguelite.passive.feedback.tideguard", "Tideguard: Guard"), Color(0.5, 0.8, 1.0, 1.0))
			_show_class_passive_feedback(manager, caster, "p0_cleric_tideguard", GameText.text("roguelite.passive.feedback.tideguard", "Tideguard: Guard"), Color(0.5, 0.8, 1.0, 1.0))

static func on_heal_completed(manager, caster, target, skill, target_was_low: bool = false) -> void:
	if caster == null or target == null or not is_instance_valid(caster) or not is_instance_valid(target):
		return
	if skill_has_mutation(skill, "mend_quick_prayer") and target_was_low:
		StatusSystem.apply_status_rounds(manager._guard_rounds_by_unit, target, 1)
		target.show_status_text(GameText.text("roguelite.mutation.feedback.guard", "Mutation: Guard"), Color(0.62, 0.87, 1.0, 1.0))
	if not has_class_passive(manager, caster, "p0_cleric_mercy_cycle"):
		return
	var last_target_key := "p0_cleric_mercy_last_target_%s" % caster.get_instance_id()
	var previous_target := int(manager._skill_runtime_context.get(last_target_key, 0))
	if previous_target != 0 and previous_target != target.get_instance_id():
		manager._skill_runtime_context["p0_cleric_mercy_cycle_actor"] = caster.get_instance_id()
	manager._skill_runtime_context[last_target_key] = target.get_instance_id()

static func is_blessed_water_for_unit(manager, unit) -> bool:
	if unit == null or not is_instance_valid(unit):
		return false
	return SurfaceSystem.is_blessed_water_for_unit(manager, unit.grid_pos, unit)

static func resists_holy_displacement(manager, target) -> bool:
	if count_team_passive(manager, "passive_holy_footing") <= 0 or target == null or not is_instance_valid(target) or target.data == null:
		return false
	if _grid(manager).get_cell_surface_id(target.grid_pos) != "holy":
		return false
	var owners: Variant = manager._skill_runtime_context.get("holy_surface_owner_by_cell", {})
	return typeof(owners) == TYPE_DICTIONARY and int((owners as Dictionary).get(target.grid_pos, -1)) == int(target.data.team)

static func on_knockback_resolved(manager, target, source_unit, origin_height: int, final_height: int) -> void:
	if target == null or not is_instance_valid(target) or source_unit == null or not is_instance_valid(source_unit):
		return
	if target.data == null or source_unit.data == null:
		return
	if target.data.team == source_unit.data.team:
		if has_class_passive(manager, source_unit, "p0_cleric_current_pull") and is_blessed_water_for_unit(manager, target):
			target.movement_buffer += maxi(1, int(target.data.move_rate))
			_show_class_passive_feedback(manager, source_unit, "p0_cleric_current_pull", GameText.text("roguelite.passive.feedback.current_pull", "Current Rescue: Free Move"), Color(0.52, 0.82, 1.0, 1.0))
		return
	if final_height < origin_height and count_team_passive(manager, "passive_descent_impact") > 0:
		StatusSystem.apply_off_balance(manager, target)
		target.show_status_text("Off Balance", Color(1.0, 0.82, 0.5, 1.0))
	if final_height < origin_height and has_class_passive(manager, source_unit, "p0_warrior_collision_mark"):
		StatusSystem.apply_off_balance(manager, target)
		target.show_status_text(GameText.text("roguelite.passive.feedback.collision_opening", "Collision Opening"), Color(1.0, 0.72, 0.36, 1.0))
		_show_class_passive_feedback(manager, source_unit, "p0_warrior_collision_mark", GameText.text("roguelite.passive.feedback.collision_opening", "Collision Opening"), Color(1.0, 0.72, 0.36, 1.0))
	if final_height < origin_height and has_class_passive(manager, source_unit, "p0_warrior_descent_lock"):
		StatusSystem.apply_status_rounds(manager._root_rounds_by_unit, target, 1)
		target.show_status_text(GameText.text("roguelite.passive.feedback.descent_lock", "Descent Lock: Root"), Color(0.78, 0.68, 0.48, 1.0))
		_show_class_passive_feedback(manager, source_unit, "p0_warrior_descent_lock", GameText.text("roguelite.passive.feedback.descent_lock", "Descent Lock: Root"), Color(0.78, 0.68, 0.48, 1.0))
	if final_height < origin_height and has_class_passive(manager, source_unit, "p0_shaman_ridge_stagger"):
		StatusSystem.apply_off_balance(manager, target)
		target.show_status_text(GameText.text("roguelite.passive.feedback.ridge_stagger", "Ridge Stagger"), Color(0.66, 0.8, 0.42, 1.0))
		_show_class_passive_feedback(manager, source_unit, "p0_shaman_ridge_stagger", GameText.text("roguelite.passive.feedback.ridge_stagger", "Ridge Stagger"), Color(0.66, 0.8, 0.42, 1.0))
	if final_height < origin_height and has_class_passive(manager, source_unit, "p0_shaman_ridge_harvest"):
		target.take_damage(8, true)
		target.show_status_text(GameText.text("roguelite.passive.feedback.ridge_harvest", "Ridge Harvest +8"), Color(0.76, 0.62, 0.34, 1.0))
		_show_class_passive_feedback(manager, source_unit, "p0_shaman_ridge_harvest", GameText.text("roguelite.passive.feedback.ridge_harvest", "Ridge Harvest +8"), Color(0.76, 0.62, 0.34, 1.0))

static func on_unit_turn_ended(manager, unit) -> void:
	if unit == null or not is_instance_valid(unit) or unit.data == null or not unit.is_alive:
		return
	if has_class_passive(manager, unit, "p0_rogue_oilshade") and _grid(manager).get_cell_surface_id(unit.grid_pos) == "oil":
		if StealthSystem.apply_stealth(manager, unit):
			_show_class_passive_feedback(manager, unit, "p0_rogue_oilshade", GameText.text("roguelite.passive.feedback.oilshade", "Oilshade: Stealth"), Color(0.65, 0.5, 0.9, 1.0))
	if has_class_passive(manager, unit, "p0_mage_volatile_vow") and unit.data != null \
			and unit.current_hp * 2 >= unit.data.get_effective_max_hp():
		unit.take_damage(4, true)
		_show_class_passive_feedback(manager, unit, "p0_mage_volatile_vow", "Volatile Vow: 4 Fire", Color(1.0, 0.36, 0.16, 1.0))
	if has_class_passive(manager, unit, "p0_rogue_mist_rest") and _grid(manager).get_cell_surface_id(unit.grid_pos) == "steam":
		var mist_key := "p0_rogue_mist_rest_round_%s" % unit.get_instance_id()
		if int(manager._skill_runtime_context.get(mist_key, -1)) != int(manager.round_number) \
				and unit.has_method("reduce_skill_cooldown_by_key") \
				and unit.reduce_skill_cooldown_by_key("skill.rogue_ambush_stab.name", 1):
			manager._skill_runtime_context[mist_key] = int(manager.round_number)
			_show_class_passive_feedback(manager, unit, "p0_rogue_mist_rest", GameText.text("roguelite.passive.feedback.mist_rest", "Mist Refit -1 Ambush CD"), Color(0.65, 0.7, 1.0, 1.0))
	if _has_living_class_passive_holder(manager, "p0_cleric_rain_reserve", int(unit.data.team)) and is_blessed_water_for_unit(manager, unit):
		StatusSystem.apply_status_rounds(manager._guard_rounds_by_unit, unit, 1)
		unit.show_status_text(GameText.text("roguelite.passive.feedback.rain_reserve", "Rain Reserve: Guard"), Color(0.48, 0.78, 1.0, 1.0))

static func _has_living_class_passive_holder(manager, passive_id: String, team: int) -> bool:
	if manager == null or not "all_units" in manager:
		return false
	for unit in manager.all_units:
		if unit != null and is_instance_valid(unit) and unit.is_alive and unit.data != null \
				and int(unit.data.team) == team and has_class_passive(manager, unit, passive_id):
			return true
	return false

static func on_unit_moved(manager, unit, from_cell: Vector2i, to_cell: Vector2i) -> void:
	if unit == null or not is_instance_valid(unit) or not unit.is_alive:
		return
	if has_class_passive(manager, unit, "p0_rogue_mist_chain") \
			and _grid(manager).get_cell_surface_id(from_cell) == "steam" \
			and _grid(manager).get_cell_surface_id(to_cell) == "steam":
		manager._skill_runtime_context["p0_rogue_mist_chain_actor"] = unit.get_instance_id()
		_show_class_passive_feedback(manager, unit, "p0_rogue_mist_chain", GameText.text("roguelite.passive.feedback.mist_chain", "Mist Chain: Ambush -1 AP"), Color(0.65, 0.7, 1.0, 1.0))
	if int(manager._skill_runtime_context.get("p0_rogue_afterimage_actor", 0)) == unit.get_instance_id():
		manager._skill_runtime_context.erase("p0_rogue_afterimage_actor")
		if StealthSystem.apply_stealth(manager, unit):
			_show_class_passive_feedback(manager, unit, "p0_rogue_afterimage", GameText.text("roguelite.passive.feedback.afterimage", "Afterimage: Stealth"), Color(0.7, 0.54, 1.0, 1.0))

static func on_terrain_height_changed(manager, source_unit, cell: Vector2i, old_height: int, new_height: int, skill = null) -> void:
	if source_unit == null or not is_instance_valid(source_unit) or new_height == old_height:
		return
	var change_key := "p0_shaman_terrain_changes_%s_%s" % [source_unit.get_instance_id(), int(manager.round_number)]
	var change_count := int(manager._skill_runtime_context.get(change_key, 0)) + 1
	manager._skill_runtime_context[change_key] = change_count
	if has_class_passive(manager, source_unit, "p0_shaman_fault_memory") and change_count == 2:
		var old_ap := int(source_unit.current_ap)
		source_unit.current_ap = mini(old_ap + 1, int(source_unit.data.max_ap))
		if source_unit.current_ap != old_ap:
			manager.EventBus.unit_ap_changed.emit(source_unit, old_ap, source_unit.current_ap)
			_show_class_passive_feedback(manager, source_unit, "p0_shaman_fault_memory", GameText.text("roguelite.passive.feedback.fault_memory", "Fault Memory: +1 AP"), Color(0.7, 0.82, 0.45, 1.0))
	if new_height <= old_height:
		return
	var raised_unit = _grid(manager).get_unit_on_cell(cell)
	if raised_unit == null or not is_instance_valid(raised_unit) or raised_unit.data == null or source_unit.data == null \
			or raised_unit.data.team != source_unit.data.team:
		return
	if has_class_passive(manager, source_unit, "p0_shaman_pathgift"):
		var path_key := "p0_shaman_pathgift_round_%s" % source_unit.get_instance_id()
		if int(manager._skill_runtime_context.get(path_key, -1)) != int(manager.round_number):
			manager._skill_runtime_context[path_key] = int(manager.round_number)
			raised_unit.movement_buffer += maxi(1, int(raised_unit.data.move_rate))
			_show_class_passive_feedback(manager, source_unit, "p0_shaman_pathgift", GameText.text("roguelite.passive.feedback.pathgift", "Leyline Guide: Free Move"), Color(0.7, 0.86, 0.48, 1.0))
	if has_class_passive(manager, source_unit, "p0_shaman_wind_ladder"):
		var old_ap := int(raised_unit.current_ap)
		raised_unit.current_ap = mini(old_ap + 1, int(raised_unit.data.max_ap))
		if raised_unit.current_ap != old_ap:
			manager.EventBus.unit_ap_changed.emit(raised_unit, old_ap, raised_unit.current_ap)
			_show_class_passive_feedback(manager, source_unit, "p0_shaman_wind_ladder", GameText.text("roguelite.passive.feedback.wind_ladder", "Wind Ladder: +1 AP"), Color(0.72, 0.9, 0.62, 1.0))
	if skill_has_mutation(skill, "lift_efficient_pillar"):
		StatusSystem.apply_status_rounds(manager._guard_rounds_by_unit, raised_unit, 1)
		raised_unit.show_status_text(GameText.text("roguelite.mutation.feedback.guard", "Mutation: Guard"), Color(0.62, 0.87, 1.0, 1.0))

static func on_knockback_collision(manager, target, source_unit) -> void:
	if target == null or not is_instance_valid(target) or source_unit == null or not is_instance_valid(source_unit):
		return
	if target.data == null or source_unit.data == null or target.data.team == source_unit.data.team:
		return
	var momentum_key := "p0_warrior_momentum_round_%s" % source_unit.get_instance_id()
	var can_prime_momentum := has_class_passive(manager, source_unit, "p0_warrior_momentum") \
		and int(manager._skill_runtime_context.get(momentum_key, -1)) != int(manager.round_number)
	if not has_class_passive(manager, source_unit, "p0_warrior_collision_mark"):
		if can_prime_momentum:
			manager._skill_runtime_context[momentum_key] = int(manager.round_number)
			manager._skill_runtime_context["p0_warrior_momentum_actor"] = source_unit.get_instance_id()
		return
	StatusSystem.apply_off_balance(manager, target)
	target.show_status_text(GameText.text("roguelite.passive.feedback.collision_opening", "Collision Opening"), Color(1.0, 0.72, 0.36, 1.0))
	_show_class_passive_feedback(manager, source_unit, "p0_warrior_collision_mark", GameText.text("roguelite.passive.feedback.collision_opening", "Collision Opening"), Color(1.0, 0.72, 0.36, 1.0))
	if can_prime_momentum:
		manager._skill_runtime_context[momentum_key] = int(manager.round_number)
		manager._skill_runtime_context["p0_warrior_momentum_actor"] = source_unit.get_instance_id()

static func get_conductance_bonus_percent(manager, skill, target) -> int:
	if skill == null or target == null or not is_instance_valid(target) or not target.is_alive:
		return 0
	var passive_count := count_team_passive(manager, manager.PASSIVE_CONDUCTANCE)
	if passive_count <= 0:
		return 0
	if not skill_has_tag(skill, manager.TAG_SHOCK):
		return 0
	var surface_id: String = _grid(manager).get_cell_surface_id(target.grid_pos)
	if surface_id != "water" and surface_id != "electrified_water":
		return 0
	return passive_count * manager._get_mage_tuning_int("conductance", "damage_bonus_percent_per_stack", 20)

static func consume_conductance_surface(manager, target) -> void:
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	var g = _grid(manager)
	var surface_id: String = g.get_cell_surface_id(target.grid_pos)
	if surface_id != "water" and surface_id != "electrified_water":
		return
	g.clear_cell_surface(target.grid_pos)
	g.draw_base_map()

static func trigger_shockwave_on_collision(manager, source_unit, collided_target, center_cell: Vector2i) -> void:
	var wave_count := count_team_passive(manager, manager.PASSIVE_SHOCKWAVE)
	if wave_count <= 0:
		return
	if source_unit == null or not is_instance_valid(source_unit) or source_unit.data == null:
		return
	var g = _grid(manager)
	var radius := 1 + maxi(0, wave_count - 1)
	var nearby_cells: Array = g.get_cells_in_range(center_cell, radius) if "map_radius" in g else g.get_cells_in_range_8(center_cell, radius, 0)
	for cell in nearby_cells:
		var unit = g.get_unit_on_cell(cell)
		if unit == null or not is_instance_valid(unit) or not unit.is_alive:
			continue
		if unit == collided_target:
			continue
		if unit.data == null or unit.data.team == source_unit.data.team:
			continue
		StatusSystem.apply_off_balance(manager, unit)
		unit.show_status_text(GameText.text("battle.status.off_balance", "Off Balance"), Color(1.0, 0.82, 0.5, 1.0))

static func apply_iron_pin_zone_lock(manager, center_cell: Vector2i) -> void:
	var g = _grid(manager)
	if not g.is_valid_cell(center_cell):
		return
	if "map_radius" in g:
		for cell in g.get_neighbors(center_cell):
			if g.is_obstacle_cell(cell):
				continue
			if g.get_unit_on_cell(cell) != null:
				continue
			g.set_temporary_block(cell, 1)
	else:
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				var cell := center_cell + Vector2i(dx, dy)
				if not g.is_valid_cell(cell):
					continue
				if g.is_obstacle_cell(cell):
					continue
				if g.get_unit_on_cell(cell) != null:
					continue
				g.set_temporary_block(cell, 1)

static func trigger_reactive_guard_bonus(manager, guardian) -> void:
	if guardian == null or not is_instance_valid(guardian):
		return
	var passive_count := count_team_passive(manager, manager.PASSIVE_REACTIVE_GUARD)
	if passive_count <= 0:
		return
	StatusSystem.add_reactive_guard_bonus(manager, guardian, passive_count * 20)
	guardian.show_status_text(GameText.text("battle.status.guard", "Guard"), Color(0.62, 0.87, 1.0, 1.0))
