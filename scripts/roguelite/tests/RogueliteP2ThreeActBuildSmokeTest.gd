extends SceneTree

const TEST_SEED := 20260906
const NODE_SOURCES: Array[String] = [
	"battle", "battle", "event", "battle", "elite",
	"battle", "supply", "battle", "event", "battle",
	"elite", "battle", "supply", "battle", "battle",
]

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var run = get_root().get_node_or_null("RogueliteRun")
	assert(run != null, "RogueliteRun autoload is required")
	_verify_act_gates(run)
	var results: Dictionary = {}
	for strategy in ["concentrated", "balanced", "survival"]:
		var first: Dictionary = _simulate_route(run, strategy, TEST_SEED)
		var replay: Dictionary = _simulate_route(run, strategy, TEST_SEED)
		assert(first == replay, "fixed seed route must replay exactly: %s" % strategy)
		assert((first.get("choices", []) as Array).size() == 48, "three acts contain 15 pre-boss nodes plus one boss each")
		results[strategy] = first
	var concentrated: Dictionary = results["concentrated"]
	var balanced: Dictionary = results["balanced"]
	var survival: Dictionary = results["survival"]
	var focused_counts: Dictionary = concentrated.get("investments", {})
	var focused_mage := int(focused_counts.get("player_mage", 0))
	assert(focused_mage >= int(focused_counts.get("player_warrior", 0)) + 2 \
		and focused_mage >= int(focused_counts.get("player_cleric", 0)) + 2 \
		and focused_mage >= int(focused_counts.get("player_rogue", 0)) + 2, "concentrated route forms a distinct mage-led engine")
	assert(_investment_spread(balanced.get("investments", {})) <= _investment_spread(focused_counts), "balanced route distributes investments more evenly")
	assert(int(survival.get("non_build_choices", 0)) > int(concentrated.get("non_build_choices", 0)), "survival route prioritizes non-build recovery")
	assert(int(survival.get("estimated_hp_loss", 0)) < int(concentrated.get("estimated_hp_loss", 0)) \
		and int(survival.get("estimated_hp_loss", 0)) < int(balanced.get("estimated_hp_loss", 0)), "survival route converts recovery choices into the lowest HP-loss proxy")
	assert(int(concentrated.get("estimated_trigger_count", 0)) > 0 and int(balanced.get("estimated_trigger_count", 0)) > 0, "build routes create triggerable ability engines")
	print("[RogueliteP2ThreeActBuildSmokeTest] PASS %s" % JSON.stringify(results))
	quit(0)

func _verify_act_gates(run) -> void:
	run._persistent_state["owned_relic_ids"] = []
	run.start_new_run()
	run.debug_set_seed(TEST_SEED)
	run._run_state["cleared_floors"] = 15
	run._run_state["act_index"] = 1
	for entry in run._build_available_mutation_entries():
		assert(int((entry as Dictionary).get("min_act", 1)) == 1, "act one only offers first core mutations")
	for entry in run._build_available_active_skill_entries():
		assert(int((entry as Dictionary).get("min_act", 1)) <= 1, "act one withholds bridge and payoff skills")
	run._run_state["act_index"] = 2
	run.debug_open_offer("battle")
	assert(_raw_choices_have_tier(run, 2), "act two reward guarantees a bridge-tier choice")
	run._run_state["act_index"] = 3
	run.debug_open_offer("battle")
	assert(_raw_choices_have_tier(run, 3), "act three reward guarantees a payoff-tier choice")

func _raw_choices_have_tier(run, tier: int) -> bool:
	for raw_choice in run._run_state.get("draft_choices", []):
		if typeof(raw_choice) == TYPE_DICTIONARY and int((raw_choice as Dictionary).get("min_act", 1)) == tier:
			return true
	return false

func _simulate_route(run, strategy: String, seed: int) -> Dictionary:
	run._persistent_state["owned_relic_ids"] = []
	run.start_new_run()
	run.debug_set_seed(seed)
	var metrics := {
		"strategy": strategy,
		"choices": [],
		"investments": {},
		"non_build_choices": 0,
		"estimated_battle_rounds": 0,
		"estimated_hp_loss": 0,
		"estimated_trigger_count": 0,
	}
	for act_index in range(1, 4):
		run._run_state["act_index"] = act_index
		for floor_index in range(NODE_SOURCES.size()):
			run._run_state["cleared_floors"] = floor_index + 1
			var source := NODE_SOURCES[floor_index]
			assert(bool(run.debug_open_offer(source).get("ok", false)), "route offer opens")
			var picked: Dictionary = _choose_raw_choice(run, strategy, metrics.get("investments", {}))
			assert(not picked.is_empty(), "route has a selectable reward")
			_apply_choice(run, picked)
			_record_choice(metrics, picked, act_index, floor_index + 1, source)
			if source == "battle":
				_record_battle_proxy(run, metrics)
		assert(bool(run.debug_open_offer("boss").get("ok", false)), "boss reward opens")
		var boss_choice: Dictionary = (run._run_state.get("draft_choices", []) as Array).front()
		_apply_choice(run, boss_choice)
		_record_choice(metrics, boss_choice, act_index, 16, "boss")
	metrics["estimated_trigger_count"] = _estimate_trigger_count(run)
	metrics["estimated_hp_loss"] = maxi(0, int(metrics["estimated_hp_loss"]) - int(metrics["non_build_choices"]) * 8)
	return metrics

func _choose_raw_choice(run, strategy: String, investments: Dictionary) -> Dictionary:
	var choices: Array = run._run_state.get("draft_choices", [])
	var best: Dictionary = {}
	var best_score := -100000
	for raw_choice in choices:
		if typeof(raw_choice) != TYPE_DICTIONARY:
			continue
		var choice: Dictionary = raw_choice
		var effect: Dictionary = choice.get("effect", {})
		var category := String(choice.get("category", ""))
		var target := String(run._resolve_effect_target_unit(effect))
		var is_build := category in ["mutation", "class_passive", "skill", "passive"]
		var score := 0
		match strategy:
			"concentrated":
				score = (120 if target == "player_mage" and is_build else 0) + (25 if not is_build else 0) + (10 if target == "player_mage" and category == "mutation" else 0)
			"balanced":
				score = (40 if is_build else 0) - int(investments.get(target, 0)) * 8
			"survival":
				score = 80 if category in ["supplies", "tactical", "event", "consumable"] else (25 if category == "passive" else 0)
		if score > best_score:
			best_score = score
			best = choice
	return best

func _apply_choice(run, choice: Dictionary) -> void:
	if String(choice.get("category", "")) == "passive" and run.get_selected_passive_ids().size() >= run.TEAM_PASSIVE_SLOT_COUNT:
		run.remove_team_passive(String(run.get_selected_passive_ids().front()))
	var effect: Dictionary = choice.get("effect", {})
	var result: Dictionary
	if run._effect_requires_skill_slot_assignment(effect):
		var target := String(run._resolve_effect_target_unit(effect))
		var slots: Array = run.get_party_skill_slots(target)
		var slot_index := slots.find("")
		if slot_index < 0:
			slot_index = slots.size() - 1
		result = run.apply_draft_choice_to_skill_slot(String(choice.get("id", "")), target, slot_index, true)
	else:
		result = run.apply_draft_choice(String(choice.get("id", "")))
	assert(bool(result.get("ok", false)), "selected route reward applies: %s" % choice.get("id", ""))

func _record_choice(metrics: Dictionary, choice: Dictionary, act_index: int, floor: int, source: String) -> void:
	var effect: Dictionary = choice.get("effect", {})
	var target_ids: Array = effect.get("target_unit_ids", [])
	var target := String(target_ids.front()) if not target_ids.is_empty() else ""
	var category := String(choice.get("category", ""))
	(metrics["choices"] as Array).append({"act": act_index, "floor": floor, "source": source, "id": String(choice.get("id", "")), "category": category})
	if category in ["mutation", "class_passive", "skill"] and target != "":
		var investments: Dictionary = metrics["investments"]
		investments[target] = int(investments.get(target, 0)) + 1
		metrics["investments"] = investments
	elif category not in ["passive", "relic"]:
		metrics["non_build_choices"] = int(metrics["non_build_choices"]) + 1

func _record_battle_proxy(run, metrics: Dictionary) -> void:
	var total_investments := 0
	for value in (metrics.get("investments", {}) as Dictionary).values():
		total_investments += int(value)
	var team_passives: int = int(run.get_selected_passive_ids().size())
	var rounds := maxi(2, 7 - int((total_investments + team_passives * 2) / 7))
	metrics["estimated_battle_rounds"] = int(metrics["estimated_battle_rounds"]) + rounds
	metrics["estimated_hp_loss"] = int(metrics["estimated_hp_loss"]) + maxi(0, rounds * 3 - team_passives)

func _estimate_trigger_count(run) -> int:
	var count: int = int(run.get_selected_passive_ids().size())
	for unit_id in run.get_party_unit_ids():
		var state: Dictionary = run._get_party_unit_state(unit_id)
		count += (state.get("class_passive_ids", []) as Array).size()
		for mutation_ids in (state.get("skill_mutation_ids", {}) as Dictionary).values():
			count += (mutation_ids as Array).size()
	return count

func _investment_spread(raw_counts: Variant) -> int:
	var counts: Dictionary = raw_counts if typeof(raw_counts) == TYPE_DICTIONARY else {}
	var values: Array[int] = []
	for unit_id in ["player_warrior", "player_mage", "player_cleric", "player_rogue"]:
		values.append(int(counts.get(unit_id, 0)))
	return values.max() - values.min()
