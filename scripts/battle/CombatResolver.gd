extends RefCounted

const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")
const BattlePassiveSystem = preload("res://scripts/battle/BattlePassiveSystem.gd")
const StealthSystem = preload("res://scripts/battle/StealthSystem.gd")
const FirstHitWardModule = preload("res://scripts/battle/skills/modules/FirstHitWardModule.gd")
const EnemyTraitSystem = preload("res://scripts/battle/enemies/EnemyTraitSystem.gd")

static func _grid(manager):
	return manager.hex_grid if "hex_grid" in manager and manager.hex_grid != null else manager.iso_grid

static func apply_combat_damage(manager, attacker, target, raw_damage: int, defer_death: bool = false, damage_color: Color = Color.WHITE, skill = null) -> Dictionary:
	var result: Dictionary = {"final_target": target, "damage": 0}
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return result
	var final_target = target
	var redirected_guardian = null
	if attacker != null and is_instance_valid(attacker) and attacker.data != null:
		var guardian = StatusSystem.find_damage_transfer_guardian_for_target(manager, target)
		if guardian != null and guardian != target and guardian.data != null and guardian.data.team == target.data.team and attacker.data.team != target.data.team:
			final_target = guardian
			redirected_guardian = guardian
			final_target.show_status_text(GameText.text("battle.status.link", "Linked"), Color(0.75, 0.92, 1.0, 1.0))
			manager._trigger_reactive_guard_bonus(guardian)
		if target.data != null and attacker.data.team != target.data.team and _is_attacker_on_friendly_holy_surface(manager, attacker):
			StatusSystem.apply_status_rounds(manager._guard_rounds_by_unit, attacker, 1)
			attacker.show_status_text(GameText.text("battle.status.guard", "Guard"), Color(0.62, 0.87, 1.0, 1.0))

	var final_damage: int = maxi(0, raw_damage)
	BattlePassiveSystem.before_skill_damage(manager, attacker)
	final_damage = BattlePassiveSystem.apply_incoming_damage_modifiers(manager, final_target, final_damage)
	final_damage = FirstHitWardModule.consume_damage_reduction(manager, final_target, attacker, final_damage)
	if StatusSystem.get_status_rounds(manager._guard_rounds_by_unit, final_target) > 0:
		final_damage = maxi(0, int(ceil(float(final_damage) * 0.7)))
		final_target.show_status_text(GameText.text("battle.status.guard", "Guard"), Color(0.62, 0.87, 1.0, 1.0))
	if StatusSystem.get_status_rounds(manager._armor_break_rounds_by_unit, final_target) > 0:
		var bonus_pct: float = manager._get_mage_tuning_float("phase_mortar", "armor_break_damage_bonus_percent", 25.0)
		if bonus_pct > 0.0:
			final_damage = maxi(0, int(ceil(float(final_damage) * (1.0 + bonus_pct / 100.0))))
	var passive_bonus_pct := BattlePassiveSystem.get_skill_damage_bonus_percent(manager, skill, final_target)
	if passive_bonus_pct > 0:
		final_damage = maxi(0, int(ceil(float(final_damage) * (1.0 + float(passive_bonus_pct) / 100.0))))
	var conductance_bonus_pct := BattlePassiveSystem.get_conductance_bonus_percent(manager, skill, final_target)
	if conductance_bonus_pct > 0:
		final_damage = maxi(0, int(ceil(float(final_damage) * (1.0 + float(conductance_bonus_pct) / 100.0))))
	var trait_tags: Array[String] = EnemyTraitSystem.get_damage_tags(skill)
	_apply_spirit_reveal(manager, final_target, trait_tags)
	var trait_result: Dictionary = _evaluate_trait_damage_with_reveal(manager, final_target, final_damage, skill, trait_tags)
	final_damage = int(trait_result.get("damage", final_damage))
	var trait_relation := String(trait_result.get("relation", EnemyTraitSystem.RELATION_NORMAL))
	if trait_relation != EnemyTraitSystem.RELATION_NORMAL:
		EnemyTraitSystem.show_relation(final_target, trait_relation)
	result["trait_relation"] = trait_relation
	result["trait_tag"] = String(trait_result.get("matched_tag", ""))
	# Check lethality after all multipliers. Otherwise resistance could consume a
	# Death Ward for a hit that the Trait would have made non-lethal.
	if attacker != null and is_instance_valid(attacker) and attacker.data != null and final_target.data != null \
			and attacker.data.team != final_target.data.team \
			and StatusSystem.get_status_rounds(manager._death_ward_rounds_by_unit, final_target) > 0 \
			and final_target.current_hp > 0 and final_damage >= final_target.current_hp:
		final_damage = maxi(0, final_target.current_hp - 1)
		manager._death_ward_rounds_by_unit.erase(final_target.get_instance_id())
		final_target.show_status_text(GameText.text("skill.tag.death_ward", "Death Ward"), Color(1.0, 0.96, 0.65, 1.0))

	var guard_oath_guardian = null
	if final_target == target and attacker != null and is_instance_valid(attacker) and attacker.data != null and target.data != null and attacker.data.team != target.data.team:
		guard_oath_guardian = StatusSystem.find_guard_oath_guardian_for_target(manager, target)
	if guard_oath_guardian != null and is_instance_valid(guard_oath_guardian):
		var ratio: float = float(manager._guard_oath_ratio_by_guardian.get(guard_oath_guardian.get_instance_id(), 0.5))
		var transferred_damage: int = clampi(int(ceil(float(final_damage) * ratio)), 0, final_damage)
		var target_hp_before: int = final_target.current_hp
		var guardian_hp_before: int = guard_oath_guardian.current_hp
		final_target.take_damage(final_damage - transferred_damage, defer_death, damage_color)
		guard_oath_guardian.take_damage(transferred_damage, defer_death, damage_color)
		manager._dispatch_skill_damage_taken(final_target, attacker, target_hp_before - final_target.current_hp)
		manager._dispatch_skill_damage_taken(guard_oath_guardian, attacker, guardian_hp_before - guard_oath_guardian.current_hp)
		guard_oath_guardian.show_status_text(GameText.text("battle.status.guard_oath", "Guard Oath"), Color(0.72, 0.9, 1.0, 1.0))
		StatusSystem.consume_guard_oath(manager, guard_oath_guardian)
		result["transferred_damage"] = transferred_damage
	else:
		var target_hp_before: int = final_target.current_hp
		final_target.take_damage(final_damage, defer_death, damage_color)
		manager._dispatch_skill_damage_taken(final_target, attacker, target_hp_before - final_target.current_hp)
	if redirected_guardian != null and is_instance_valid(redirected_guardian):
		var guardian_id: int = redirected_guardian.get_instance_id()
		if manager._intercept_counter_ready_by_guardian.has(guardian_id):
			StatusSystem.apply_status_rounds(manager._counter_rounds_by_unit, redirected_guardian, 1)
			manager._intercept_counter_ready_by_guardian.erase(guardian_id)
			redirected_guardian.show_status_text(GameText.text("battle.status.counter", "Counter"), Color(1.0, 0.95, 0.55, 1.0))
	if conductance_bonus_pct > 0:
		BattlePassiveSystem.consume_conductance_surface(manager, final_target)
	BattlePassiveSystem.after_skill_damage(manager, attacker, final_target, skill, final_damage)
	result["final_target"] = final_target
	result["damage"] = final_damage
	# A non-null skill identifies active skill damage.  Basic attacks use their
	# shared execution boundary instead; surfaces and delayed world damage never
	# consume stealth.  The stealth system de-duplicates multi-hit casts.
	if skill != null and final_damage > 0 and attacker != null and is_instance_valid(attacker):
		StealthSystem.consume_stealth_on_attack(manager, attacker)
	if attacker != null and is_instance_valid(attacker):
		manager.EventBus.unit_attacked.emit(attacker, final_target, final_damage)
	await try_trigger_counter(manager, final_target, attacker)
	return result

static func _apply_spirit_reveal(manager, target, tags: Array[String]) -> void:
	if manager == null or target == null or not is_instance_valid(target) or target.data == null:
		return
	if String(target.data.creature_type) != "spirit" or (not tags.has("magic") and not tags.has("holy")):
		return
	var revealed: Dictionary = manager._skill_runtime_context.get("revealed_spirit_until_round", {})
	revealed[target.get_instance_id()] = int(manager.round_number) + 1
	manager._skill_runtime_context["revealed_spirit_until_round"] = revealed
	target.show_status_text(GameText.text("battle.status.revealed", "Revealed"), Color(0.78, 0.84, 1.0, 1.0))

static func _evaluate_trait_damage_with_reveal(manager, target, raw_damage: int, skill, tags: Array[String]) -> Dictionary:
	if manager != null and target != null and is_instance_valid(target) and target.data != null \
			and String(target.data.creature_type) == "spirit" and tags.has("physical"):
		var revealed: Dictionary = manager._skill_runtime_context.get("revealed_spirit_until_round", {})
		if int(revealed.get(target.get_instance_id(), -1)) >= int(manager.round_number):
			return EnemyTraitSystem.evaluate_damage(null, raw_damage, tags)
	return EnemyTraitSystem.evaluate_incoming_damage(target, raw_damage, skill)

static func _is_attacker_on_friendly_holy_surface(manager, attacker) -> bool:
	if manager == null or attacker == null or not is_instance_valid(attacker) or attacker.data == null:
		return false
	if _grid(manager).get_cell_surface_id(attacker.grid_pos) != "holy":
		return false
	if not manager._skill_runtime_context.has("holy_surface_owner_by_cell"):
		return false
	var owners = manager._skill_runtime_context.get("holy_surface_owner_by_cell", {})
	if typeof(owners) != TYPE_DICTIONARY:
		return false
	return int(owners.get(attacker.grid_pos, -1)) == int(attacker.data.team)

static func try_trigger_counter(manager, defender, attacker) -> void:
	if defender == null or not is_instance_valid(defender) or attacker == null or not is_instance_valid(attacker):
		return
	if not defender.is_alive or not attacker.is_alive:
		return
	if defender.data == null or attacker.data == null:
		return
	if defender.data.team == attacker.data.team:
		return
	if StatusSystem.get_status_rounds(manager._counter_rounds_by_unit, defender) <= 0:
		return
	if not manager._is_in_basic_attack_range(defender, attacker.grid_pos):
		return
	if not manager._has_basic_attack_line_of_sight(defender, defender.grid_pos, attacker.grid_pos):
		return
	StatusSystem.clear_counter_rounds(manager, defender)
	defender.show_status_text(GameText.text("battle.status.counter", "Counter"), Color(1.0, 0.95, 0.55, 1.0))
	defender.face_towards_cell(attacker.grid_pos)
	var counter_damage: int = maxi(1, int(round(float(defender.data.get_effective_attack()) * 0.7)))
	attacker.take_damage(counter_damage)
	manager.EventBus.unit_attacked.emit(defender, attacker, counter_damage)
	await manager.get_tree().create_timer(0.1).timeout

static func apply_seismic_guard_burst_hit(manager, guard, target, base_damage: int, damage_multiplier: float, knockback_force: int) -> void:
	if guard == null or not is_instance_valid(guard) or not guard.is_alive:
		return
	if target == null or not is_instance_valid(target) or not target.is_alive:
		return
	if guard.data == null:
		return
	var damage: int = int(base_damage + guard.data.get_effective_attack() * damage_multiplier)
	var hit_result: Dictionary = await apply_combat_damage(manager, guard, target, damage, true)
	var displaced_target = hit_result.get("final_target", target)
	if is_instance_valid(displaced_target) and displaced_target.is_alive and manager._can_displace_target(displaced_target):
		await manager._apply_knockback(displaced_target, guard.grid_pos, knockback_force, guard)
	if is_instance_valid(displaced_target) and displaced_target.is_alive:
		manager._interrupt_unit_action(displaced_target)
