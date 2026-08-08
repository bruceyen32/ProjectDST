class_name BossPhaseController
extends RefCounted

var active_phase_id: String = ""
var phase_changed: bool = false

func update_phase(manager, unit, profile: BossAIProfile) -> BossPhaseProfile:
	phase_changed = false
	if unit == null or not is_instance_valid(unit) or unit.data == null or profile == null:
		return null
	var max_hp := maxi(1, int(unit.data.get_effective_max_hp()))
	var hp_ratio := float(unit.current_hp) / float(max_hp)
	var selected: BossPhaseProfile = null
	for phase in profile.phases:
		if phase == null or int(manager.round_number) < phase.minimum_round:
			continue
		if hp_ratio <= phase.hp_ratio_threshold:
			if selected == null or phase.hp_ratio_threshold < selected.hp_ratio_threshold:
				selected = phase
	if selected != null and selected.phase_id != active_phase_id:
		phase_changed = true
		active_phase_id = selected.phase_id
		var intent := selected.intent_key if not selected.intent_key.is_empty() else selected.phase_id.capitalize()
		if unit.has_method("show_status_text"):
			unit.show_status_text(intent, Color(1.0, 0.62, 0.2, 1.0))
		print("[EnemyAI][BossPhase] %s -> %s" % [unit.name, active_phase_id])
	return selected
