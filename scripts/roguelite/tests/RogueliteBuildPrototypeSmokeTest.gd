extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var run = get_root().get_node_or_null("RogueliteRun")
	assert(run != null, "RogueliteRun autoload is required")
	run.start_new_run()
	run.debug_set_seed(20260903)
	for unit_id in run.get_party_unit_ids():
		var starting_slots: Array = run.get_party_skill_slots(unit_id)
		assert(starting_slots.size() >= 2 and not String(starting_slots[0]).is_empty() and not String(starting_slots[1]).is_empty(), "two starting cores are preselected")
		var active_entries: Array = run._build_available_active_skill_entries()
		var unselected_core_offered := false
		for entry in active_entries:
			var effect: Dictionary = (entry as Dictionary).get("effect", {})
			if run._resolve_effect_target_unit(effect) == unit_id and String((entry as Dictionary).get("id", "")).begins_with("starting_skill_"):
				var offered_skill_id := String(effect.get("skill_id", "")).strip_edges().to_lower()
				assert(not starting_slots.has(offered_skill_id), "an owned starting skill is not offered again")
				unselected_core_offered = true
		assert(unselected_core_offered, "the unselected third core remains available in reward offers")

	var passive_entries: Array = run._build_available_class_passive_entries({})
	assert(not passive_entries.is_empty(), "P0 class passive pool is available")
	var act_one_team_passives: Array = run._build_passive_draft_entries()
	for passive_entry in act_one_team_passives:
		var passive_effect: Dictionary = (passive_entry as Dictionary).get("effect", {})
		assert(String(passive_effect.get("passive_id", "")) != "passive_area_surge", "area surge is withheld from the first act")
	var fireball = preload("res://scripts/units/SkillDataCsvLoader.gd").load_skill("mage_fireball")
	assert(fireball != null and fireball.base_damage == 35 and is_equal_approx(fireball.damage_multiplier, 0.65) and fireball.area_radius == 0, "fireball base values match current tuning and remain single-target before mutation")
	for class_id in ["warrior", "mage", "rogue", "cleric", "shaman"]:
		var class_count := 0
		var functional_count := 0
		for raw_passive in (run._mode_data.get("passive_catalog", {}) as Dictionary).values():
			if typeof(raw_passive) == TYPE_DICTIONARY:
				var passive: Dictionary = raw_passive
				if String(passive.get("class_id", "")) == class_id:
					class_count += 1
					if String(passive.get("effect_status", "")) == "functional":
						functional_count += 1
		assert(class_count >= 6, "class passive pool has six choices: %s" % class_id)
		assert(functional_count == class_count, "all class passives are functional: %s" % class_id)
	var first_passive: Dictionary = passive_entries.front()
	var target_unit_id := String((first_passive.get("effect", {}) as Dictionary).get("target_unit_ids", [""])[0])
	var passive_id := String((first_passive.get("effect", {}) as Dictionary).get("passive_id", ""))
	run._run_state["draft_choices"] = [first_passive]
	run._run_state["draft_picks_remaining"] = 1
	run._run_state["stage"] = "draft"
	var apply_result: Dictionary = run.apply_draft_choice(String(first_passive.get("id", "")))
	assert(bool(apply_result.get("ok", false)), "class passive choice applies")
	var snapshot: Dictionary = run.debug_get_build_snapshot()
	var found_passive := false
	for unit in snapshot.get("units", []):
		if typeof(unit) == TYPE_DICTIONARY and String((unit as Dictionary).get("unit_id", "")) == target_unit_id:
			found_passive = passive_id in ((unit as Dictionary).get("class_passive_ids", []) as Array)
	assert(found_passive, "class passive persists in the build snapshot")
	assert(not run.get_selected_class_passive_rows().is_empty(), "class passive is exposed in workbench summary")
	var mutation_entries: Array = run._build_available_mutation_entries()
	assert(not mutation_entries.is_empty(), "core mutation pool is available")
	var first_mutation: Dictionary = mutation_entries.front()
	run._run_state["draft_choices"] = [first_mutation]
	run._run_state["draft_picks_remaining"] = 1
	var mutation_result: Dictionary = run.apply_draft_choice(String(first_mutation.get("id", "")))
	assert(bool(mutation_result.get("ok", false)), "core mutation choice applies")
	var mutation_effect: Dictionary = first_mutation.get("effect", {})
	var mutated_unit_id := String(run._resolve_effect_target_unit(mutation_effect))
	var mutated_skill_id := String(mutation_effect.get("skill_id", ""))
	var applied_mutation_id := String(mutation_effect.get("mutation_id", ""))
	var base_mutated_skill = preload("res://scripts/units/SkillDataCsvLoader.gd").load_skill(mutated_skill_id)
	var runtime_mutation_found := false
	for runtime_skill in run.get_party_unit_data()[mutated_unit_id].skills:
		if runtime_skill != null and String(runtime_skill.skill_name_key) == String(base_mutated_skill.skill_name_key):
			runtime_mutation_found = (runtime_skill.get_meta("roguelite_mutation_ids", []) as Array).has(applied_mutation_id)
	assert(runtime_mutation_found, "selected core mutation reaches runtime SkillData metadata")
	var has_branch_details := false
	var has_class_passive_details := false
	for summary in run.get_party_summary_rows():
		if typeof(summary) != TYPE_DICTIONARY:
			continue
		for skill in (summary as Dictionary).get("skill_details", []):
			if typeof(skill) == TYPE_DICTIONARY and not ((skill as Dictionary).get("mutations", []) as Array).is_empty():
				has_branch_details = true
		if not ((summary as Dictionary).get("class_passives", []) as Array).is_empty():
			has_class_passive_details = true
	assert(has_branch_details, "party status data includes acquired skill branch details")
	assert(has_class_passive_details, "party status data includes class passive details")

	var proof_result: Dictionary = run.debug_start_proof("firefoot")
	assert(bool(proof_result.get("ok", false)), "firefoot build proof starts")
	var proof_bus = get_root().get_node_or_null("EventBus")
	assert(proof_bus != null and proof_bus.has_method("peek_pending_combat_init_payload"), "proof payload is queued on EventBus")
	var proof_payload: Dictionary = proof_bus.peek_pending_combat_init_payload()
	assert(String(proof_payload.get("note", "")).contains("firefoot"), "proof payload identifies selected proof")
	assert(not (proof_payload.get("preplaced_surfaces", []) as Array).is_empty(), "firefoot proof preplaces its required surface")
	proof_bus.clear_build_feedback_log()
	proof_bus.emit_build_feedback({"ability_id": "p0_mage_firefoot", "text": "Firefoot +25%"})
	assert(run.debug_show_trigger_log().size() == 1, "build feedback is exposed to debug tooling")

	for source in ["battle", "elite", "event", "supply", "boss"]:
		var offer_result: Dictionary = run.debug_open_offer(source)
		assert(bool(offer_result.get("ok", false)), "debug offer source opens: %s" % source)
		var choices: Array = run.get_draft_choices()
		assert(choices.size() == (2 if source == "event" else 3), "debug offer has expected choice count: %s" % source)
		var build_choice_count := 0
		var category_ids: Array[String] = []
		for choice in choices:
			assert(not String((choice as Dictionary).get("title", "")).is_empty(), "offer title is localized")
			assert(not String((choice as Dictionary).get("description", "")).is_empty(), "offer description is localized")
			var category := String((choice as Dictionary).get("category", ""))
			category_ids.append(category)
			if category in ["mutation", "class_passive", "skill", "relic"]:
				build_choice_count += 1
		if source == "battle":
			assert(build_choice_count >= 2, "normal reward retains at least two build decisions: %s" % source)
			assert(not category_ids.has("relic"), "ordinary rewards do not offer relics")
		elif source == "event":
			assert(category_ids.all(func(category: String) -> bool: return category == "event"), "event uses its dedicated choice type")
		elif source == "elite":
			assert(category_ids.all(func(category: String) -> bool: return category == "passive"), "elite offers only team passives")
		elif source == "supply":
			assert(not category_ids.has("mutation") and not category_ids.has("class_passive") and not category_ids.has("skill"), "supply offers no skills or passives")
		elif source == "boss":
			assert(category_ids.all(func(category: String) -> bool: return category == "relic"), "boss offers only relics")

	run.debug_open_offer("event")
	var scout_choice: Dictionary = {}
	for raw_choice in run.get_draft_choices():
		if String((raw_choice as Dictionary).get("effect_type", "")) == "grant_map_intel":
			scout_choice = raw_choice
			break
	assert(not scout_choice.is_empty(), "special event offers a route-intel decision")
	assert(bool(run.apply_draft_choice(String(scout_choice.get("id", ""))).get("ok", false)), "special event choice applies")
	assert(int(run._run_state.get("map_intel_bonus", 0)) == 2, "event route intel persists in run state")
	run._generate_special_event_choices({"id": "f5_store"})
	var fallback_event_choices: Array = run.get_draft_choices()
	assert(fallback_event_choices.size() == 2, "every event has a deliberate two-option fallback")
	for fallback_choice in fallback_event_choices:
		assert(String((fallback_choice as Dictionary).get("category", "")) == "event", "fallback events do not become generic rewards")

	# Full elite capacity remains an intentional replace flow, not an invalid offer.
	run._run_state["team_passive_ids"] = ["passive_stagger_pursuit", "passive_frozen_sentence", "passive_high_ground_pressure"]
	run.debug_open_offer("elite")
	assert(run.get_draft_choices().size() == 3, "full elite capacity still presents three candidate replacements")
	var equipped_team_passive := String((run._run_state.get("team_passive_ids", []) as Array).front())
	assert(run.remove_team_passive(equipped_team_passive), "an equipped team passive can be removed before replacement")
	assert(run.get_selected_passive_ids().size() == 2, "removing a team passive opens a replacement slot")

	var tonic_choice: Dictionary = run._make_consumable_reward_entry("surge_tonic")
	run._run_state["draft_choices"] = [tonic_choice]
	run._run_state["draft_picks_remaining"] = 1
	run._run_state["stage"] = "draft"
	assert(bool(run.apply_draft_choice(String(tonic_choice.get("id", ""))).get("ok", false)), "supply consumable applies")
	assert(run._consume_battle_consumables() == 1, "surge tonic becomes next-battle AP")
	assert((run._run_state.get("consumable_ids", []) as Array).is_empty(), "used consumable is removed")

	var revived_unit_id := String(run.get_party_unit_ids().back())
	var revived_state: Dictionary = run._get_party_unit_state(revived_unit_id).duplicate(true)
	run._record_casualty(revived_unit_id, 1, revived_state)
	(run._run_state["party_unit_states"] as Dictionary).erase(revived_unit_id)
	var event_bus = get_root().get_node_or_null("EventBus")
	assert(event_bus != null and event_bus.has_method("remove_party_unit_id"), "EventBus supports party removal")
	event_bus.remove_party_unit_id(revived_unit_id)
	var revive_choice: Dictionary = run._make_revive_reward_entry()
	run._run_state["draft_choices"] = [revive_choice]
	run._run_state["draft_picks_remaining"] = 1
	run._run_state["stage"] = "draft"
	assert(bool(run.apply_draft_choice(String(revive_choice.get("id", ""))).get("ok", false)), "supply revival applies")
	assert(run.get_party_unit_ids().has(revived_unit_id), "revived hero returns to party")
	assert(run._get_party_unit_state(revived_unit_id).get("bonus_skill_ids", []) == revived_state.get("bonus_skill_ids", []), "revived hero keeps build state")

	var wounded_unit_id := String(run.get_party_unit_ids().front())
	var wounded_state: Dictionary = run._get_party_unit_state(wounded_unit_id)
	var wounded_max_hp: int = run._get_party_unit_max_hp(wounded_unit_id)
	wounded_state["current_hp"] = wounded_max_hp - 20
	(run._run_state["party_unit_states"] as Dictionary)[wounded_unit_id] = wounded_state
	assert(run._party_has_missing_hp(), "persistent party HP identifies a wounded party member")
	run._heal_party_between_battles(12)
	assert(run._get_party_unit_current_hp(wounded_unit_id) == wounded_max_hp - 8, "supply treatment restores persistent HP")

	var migrated_checkpoint: Dictionary = run._migrate_run_state({
		"active": true,
		"party_unit_states": {"player_warrior": {"bonus_skill_ids": ["warrior_shoulder_charge", "warrior_shield_stance", "", ""]}},
	})
	assert(migrated_checkpoint.has("consumable_ids") and migrated_checkpoint.has("map_intel_bonus"), "old checkpoint gains P1 state defaults")
	var migrated_unit: Dictionary = (migrated_checkpoint.get("party_unit_states", {}) as Dictionary).get("player_warrior", {})
	assert(migrated_unit.has("class_passive_ids") and migrated_unit.has("skill_mutation_ids"), "old checkpoint unit receives build-state defaults")

	print("[RogueliteBuildPrototypeSmokeTest] PASS")
	quit(0)
