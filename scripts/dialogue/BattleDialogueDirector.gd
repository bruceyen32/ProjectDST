class_name BattleDialogueDirector
extends Node

const Loader = preload("res://scripts/dialogue/BattleDialogueDataLoader.gd")
const Evaluator = preload("res://scripts/dialogue/BattleDialogueConditionEvaluator.gd")
const History = preload("res://scripts/dialogue/BattleDialogueHistory.gd")
const Presenter = preload("res://scripts/dialogue/PrePostDialoguePresenter.gd")
const BubbleLayer = preload("res://scripts/dialogue/BattleSpeechBubbleLayer.gd")
var context: Dictionary = {}
var _catalog
var _history
var _presenter
var _battle_manager
var _post_started := false
var _bubble_layer
var _serial := 0
var _reactive_count := 0
var _last_reactive_time := -99.0
var _last_layer_time := {"encounter": -99.0, "relationship": -99.0, "quest": -99.0}
var _played_relationship_pairs: Dictionary = {}
var _last_ally_attacker_by_target: Dictionary = {}
var _recorded_combo_keys: Dictionary = {}

func setup(owner_scene: Node, battle_manager: Node, battle_context: Dictionary) -> void:
	_battle_manager = battle_manager; context = battle_context.duplicate(true); _catalog = Loader.new(); _history = History.new(); _history.setup(get_node_or_null("/root/RogueliteRun")); _catalog.load_catalog()
	for error in _catalog.errors: push_warning("[Dialogue] %s" % error)
	_presenter = Presenter.new(); owner_scene.add_child(_presenter)
	_bubble_layer = BubbleLayer.new(); owner_scene.add_child(_bubble_layer); _bubble_layer.setup(_battle_manager)
	var event_bus := get_node_or_null("/root/EventBus")
	if event_bus != null:
		if not event_bus.battle_outcome_decided.is_connected(_on_battle_outcome_decided): event_bus.battle_outcome_decided.connect(_on_battle_outcome_decided)
		if not event_bus.round_started.is_connected(_on_round_started): event_bus.round_started.connect(_on_round_started)
		if not event_bus.unit_used_skill.is_connected(_on_unit_used_skill): event_bus.unit_used_skill.connect(_on_unit_used_skill)
		if not event_bus.unit_attacked.is_connected(_on_unit_attacked): event_bus.unit_attacked.connect(_on_unit_attacked)
		if not event_bus.unit_hp_changed.is_connected(_on_unit_hp_changed): event_bus.unit_hp_changed.connect(_on_unit_hp_changed)
		if not event_bus.unit_died.is_connected(_on_unit_died): event_bus.unit_died.connect(_on_unit_died)
		if not event_bus.relationship_event_emitted.is_connected(_on_relationship_event): event_bus.relationship_event_emitted.connect(_on_relationship_event)

func play_pre_battle_if_any() -> void: await _play("pre_battle", "battle_loaded", {})

func _on_battle_outcome_decided(winner: String, snapshot: Dictionary) -> void:
	if _post_started: return
	_post_started = true
	if winner == "player" and String(context.get("node_type", "")) == "boss": _record_boss_victory_relationships()
	await _play("post_battle", "battle_outcome", {"winner": winner, "snapshot": snapshot})
	if is_instance_valid(_battle_manager): _battle_manager.finalize_battle(winner)

func _on_round_started(round_number: int) -> void:
	_emit_reactive("round_started", {"round": round_number})

func _on_unit_used_skill(unit: Node, skill_id: String, targets: Array) -> void:
	_emit_reactive("skill_used", _unit_fact(unit, {"skill_id": skill_id, "target_count": targets.size(), "round": _battle_manager.round_number}))

func _on_unit_attacked(attacker: Node, target: Node, _damage: int) -> void:
	if attacker == null or target == null or attacker.data == null or target.data == null: return
	if int(attacker.data.team) != 0 or int(target.data.team) == 0: return
	var actor_id := String(attacker.get_meta("unit_id", "")).to_lower()
	var target_id := String(target.get_meta("unit_id", "")).to_lower()
	if actor_id.is_empty() or target_id.is_empty(): return
	var round_number := int(_battle_manager.round_number)
	var previous: Dictionary = _last_ally_attacker_by_target.get(target_id, {})
	var previous_actor := String(previous.get("actor_unit_id", ""))
	if not previous_actor.is_empty() and previous_actor != actor_id and int(previous.get("round", -1)) == round_number:
		var pair_ids := [previous_actor, actor_id]; pair_ids.sort()
		var combo_key := "%d|%s|%s|%s" % [round_number, target_id, pair_ids[0], pair_ids[1]]
		if not _recorded_combo_keys.has(combo_key):
			_recorded_combo_keys[combo_key] = true
			_on_relationship_event({
				"relationship_event_id": "combo_assist",
				"first_unit_id": previous_actor,
				"second_unit_id": actor_id,
				"actor_unit_id": actor_id,
				"target_unit_id": previous_actor,
				"event_id": "combo-%s" % combo_key,
				"round": round_number,
			})
	_last_ally_attacker_by_target[target_id] = {"actor_unit_id": actor_id, "round": round_number}

func _on_unit_hp_changed(unit: Node, old_hp: int, new_hp: int) -> void:
	if unit != null and unit.data != null and old_hp > 0 and new_hp * 100 <= int(unit.data.get_effective_max_hp()) * 30 and old_hp * 100 > int(unit.data.get_effective_max_hp()) * 30:
		var hp_percent := int(roundi(float(new_hp) * 100.0 / maxf(1.0, float(unit.data.get_effective_max_hp()))))
		_emit_reactive("hp_threshold_crossed", _unit_fact(unit, {"amount": old_hp - new_hp, "hp_percent": hp_percent, "round": _battle_manager.round_number}))

func _on_unit_died(unit: Node) -> void:
	_emit_reactive("unit_defeated", _unit_fact(unit, {"round": _battle_manager.round_number}))

func _on_relationship_event(event: Dictionary) -> void:
	var run_service := get_node_or_null("/root/RogueliteRun")
	if run_service != null and run_service.has_method("record_relationship_event"):
		run_service.record_relationship_event(event)
	_refresh_dynamic_context()
	var fact := event.duplicate(true)
	fact["relationship_event_id"] = String(fact.get("relationship_event_id", fact.get("type", ""))).to_lower()
	_emit_reactive("relationship_event", fact)

func _record_boss_victory_relationships() -> void:
	var party: Array = context.get("party_unit_ids", [])
	for first_index in party.size():
		for second_index in range(first_index + 1, party.size()):
			_on_relationship_event({"relationship_event_id": "boss_victory_together", "first_unit_id": party[first_index], "second_unit_id": party[second_index], "event_id": "boss-victory-%s-%s" % [party[first_index], party[second_index]]})

func _unit_fact(unit: Node, extra: Dictionary) -> Dictionary:
	var fact := extra.duplicate(true)
	if unit != null and is_instance_valid(unit):
		fact["actor_unit_id"] = String(unit.get_meta("unit_id", ""))
		fact["actor_class_id"] = String(unit.data.class_id) if unit.data != null else ""
	return fact

func _emit_reactive(trigger: String, fact: Dictionary) -> void:
	if _post_started or _reactive_count >= 2 or Time.get_ticks_msec() / 1000.0 - _last_reactive_time < 4.0: return
	_serial += 1; fact["event_id"] = "dialogue-%d" % _serial; fact["type"] = trigger; fact["serial"] = _serial
	var event_bus := get_node_or_null("/root/EventBus")
	if event_bus != null: event_bus.battle_dialogue_fact_emitted.emit(fact.duplicate(true))
	var selected := _select("reactive", trigger, fact)
	if selected.is_empty(): return
	var raw_lines: Array = _catalog.lines_by_id.get(String(selected.get("dialogue_id", "")), [])
	if raw_lines.is_empty(): return
	var line: Dictionary = (raw_lines[0] as Dictionary).duplicate(true)
	var speaker := _resolve_speaker(String(line.get("speaker", "")), fact)
	if speaker.is_empty() or speaker == "$narrator": return
	_mark_selected_played(selected); _reactive_count += 1; _last_reactive_time = Time.get_ticks_msec() / 1000.0
	var duration_text := String(line.get("duration_sec", "")).strip_edges()
	var duration := float(duration_text) if not duration_text.is_empty() else 3.5
	_bubble_layer.enqueue({"speaker": speaker, "text": GameText.text(String(line.get("text_key", "")), String(line.get("text_key", ""))), "duration": duration, "priority": int(selected.get("priority", 0))})

func _play(phase: String, trigger: String, fact: Dictionary) -> void:
	var selected := _select(phase, trigger, fact)
	if selected.is_empty(): return
	var lines: Array = []
	for raw_line in _catalog.lines_by_id.get(String(selected.get("dialogue_id", "")), []):
		var line: Dictionary = (raw_line as Dictionary).duplicate(true)
		var resolved_speaker := _resolve_speaker(String(line.get("speaker", "$narrator")), fact)
		line["speaker_id"] = resolved_speaker
		line["speaker_name"] = _speaker_name(resolved_speaker)
		lines.append(line)
	if lines.is_empty(): return
	_mark_selected_played(selected); _presenter.play(lines); await _presenter.finished

func _speaker_name(selector: String) -> String:
	if selector == "$narrator": return GameText.text("battle_dialogue.ui.narrator", "Narrator")
	for unit in _battle_manager.units_layer.get_children():
		if unit.has_meta("unit_id") and String(unit.get_meta("unit_id", "")) == selector and unit.data != null: return unit.data.get_display_name()
	return selector

func _resolve_speaker(selector: String, fact: Dictionary) -> String:
	if selector == "$actor": return String(fact.get("actor_unit_id", ""))
	return selector

func debug_candidates(phase: String, trigger: String, fact: Dictionary = {}) -> Array[Dictionary]:
	_refresh_dynamic_context()
	var rows: Array[Dictionary] = []
	for rule in _catalog.candidates(phase, trigger):
		var result: Dictionary = Evaluator.evaluate(rule, context, fact)
		rows.append({"dialogue_id": rule.get("dialogue_id", ""), "source_layer": rule.get("source_layer", "encounter"), "priority": rule.get("priority", 0), "exclusivity_group": rule.get("exclusivity_group", ""), "eligible": result.get("eligible", false), "failure_reasons": result.get("failure_reasons", [])})
	return rows

func debug_force_play(dialogue_id: String) -> void:
	if not _catalog.rules_by_id.has(dialogue_id): return
	var rule: Dictionary = _catalog.rules_by_id[dialogue_id]
	await _play(String(rule.get("phase", "pre_battle")), String(rule.get("trigger", "battle_loaded")), {})

func _select(phase: String, trigger: String, fact: Dictionary) -> Dictionary:
	_refresh_dynamic_context()
	var group_winners: Dictionary = {}
	var ungrouped: Array[Dictionary] = []
	var highest_priority := -999999
	for rule in _catalog.candidates(phase, trigger):
		var result: Dictionary = Evaluator.evaluate(rule, context, fact)
		var scope := String(rule.get("once_scope", "battle"))
		if not bool(result.get("eligible", false)) or not _history.can_play(rule) or _history.has_seen(String(rule.get("dialogue_id", "")), scope) or not _layer_allowed(rule): continue
		var group := String(rule.get("exclusivity_group", ""))
		if group.is_empty(): ungrouped.append(rule)
		elif not group_winners.has(group) or int(rule.get("priority", 0)) > int((group_winners[group] as Dictionary).get("priority", 0)): group_winners[group] = rule
	var pool: Array[Dictionary] = ungrouped
	for rule in group_winners.values(): pool.append(rule)
	var eligible: Array[Dictionary] = []
	for rule in pool:
		var priority := int(rule.get("priority", 0))
		if priority > highest_priority: eligible.clear(); highest_priority = priority
		if priority == highest_priority: eligible.append(rule)
	if eligible.is_empty(): return {}
	var total_weight := 0.0
	for rule in eligible: total_weight += maxf(0.0, float(rule.get("weight", 1.0)))
	if total_weight <= 0.0: return eligible[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(context.get("battle_seed", 0)) + int(fact.get("serial", 0)) * 7919 + ("%s:%s" % [phase, trigger]).hash()
	var roll := rng.randf() * total_weight
	for rule in eligible:
		roll -= maxf(0.0, float(rule.get("weight", 1.0)))
		if roll <= 0.0: return rule
	return eligible.back()

func _layer_allowed(rule: Dictionary) -> bool:
	var layer := String(rule.get("source_layer", "encounter"))
	var pair := String(rule.get("relationship_pair", ""))
	if layer == "relationship" and not pair.is_empty() and _played_relationship_pairs.has(pair): return false
	var minimum_gap := 8.0 if layer == "quest" else 4.0
	return Time.get_ticks_msec() / 1000.0 - float(_last_layer_time.get(layer, -99.0)) >= minimum_gap

func _mark_selected_played(rule: Dictionary) -> void:
	_history.mark_played(String(rule.get("dialogue_id", "")), String(rule.get("once_scope", "battle")))
	var layer := String(rule.get("source_layer", "encounter"))
	_last_layer_time[layer] = Time.get_ticks_msec() / 1000.0
	if layer == "relationship":
		var pair := String(rule.get("relationship_pair", ""))
		if not pair.is_empty(): _played_relationship_pairs[pair] = true

func _refresh_dynamic_context() -> void:
	var event_bus := get_node_or_null("/root/EventBus")
	if event_bus != null and event_bus.has_method("get_quest_state_snapshot"): context["quest_states"] = event_bus.get_quest_state_snapshot()
	var run_service := get_node_or_null("/root/RogueliteRun")
	if run_service != null and run_service.has_method("get_relationship_state_snapshot"): context["relationship_state"] = run_service.get_relationship_state_snapshot()
