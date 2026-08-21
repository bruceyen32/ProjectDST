extends SceneTree

const ReserveApModuleScript = preload("res://scripts/battle/skills/modules/ReserveApModule.gd")
const SkillExecutionContextScript = preload("res://scripts/battle/skills/modules/SkillExecutionContext.gd")

class FakeData:
	extends RefCounted
	var team: int = 0
	var max_ap: int = 6
	var ap_per_turn: int = 4

class FakeUnit:
	extends RefCounted
	var is_alive: bool = true
	var data := FakeData.new()
	var current_ap: int = 6
	var grid_pos: Vector2i = Vector2i.ZERO
	var display_max: int = 6

	func show_status_text(_text: String, _color: Color) -> void:
		pass

	func set_ap_display_max(value: int) -> void:
		display_max = value

class FakeEventBus:
	extends RefCounted
	signal unit_ap_changed(unit, old_ap, new_ap)
	signal unit_used_skill(unit, skill_name_key, cells)

class FakeManager:
	extends RefCounted
	var EventBus := FakeEventBus.new()
	var _rogue_stealth_units: Dictionary = {}
	var queued_end: bool = false
	var active_module: ReserveApModule

	func queue_end_turn_after_skill() -> void:
		queued_end = true

	func apply_stealth(unit, _preserve_next_attack: bool = false) -> bool:
		_rogue_stealth_units[unit.get_instance_id()] = {}
		return true

	func get_effective_max_ap(unit) -> int:
		var query_context := SkillExecutionContextScript.new()
		query_context.manager = self
		query_context.caster = unit
		var bonus := active_module.get_temporary_ap_max_bonus(query_context)
		return int(unit.data.max_ap) + bonus

static func _context(manager, caster) -> SkillExecutionContext:
	var context := SkillExecutionContextScript.new()
	context.manager = manager
	context.caster = caster
	context.skill = SkillData.new()
	context.skill.skill_name_key = "skill.rogue_veil_reserve.name"
	context.target_cell = caster.grid_pos
	return context

func _init() -> void:
	var module := ReserveApModuleScript.new()
	module.maximum_reserved_ap = 6
	module.maximum_total_ap = 10
	var manager := FakeManager.new()
	manager.active_module = module
	var unit := FakeUnit.new()
	var context := _context(manager, unit)

	assert(module.execute(context))
	assert(manager.queued_end, "Veil Reserve must queue turn end")
	assert(unit.current_ap == 0, "Stored AP must leave the current turn")
	assert(manager._rogue_stealth_units.has(unit.get_instance_id()), "Veil Reserve must apply stealth")

	module.on_turn_start(context)
	assert(module.get_temporary_ap_max_bonus(context) == 4, "Six stored AP must raise cap from 6 to 10, not 12")
	unit.current_ap = mini(unit.current_ap + unit.data.ap_per_turn, manager.get_effective_max_ap(unit))
	assert(unit.current_ap == 10, "Six stored AP plus four recovery must start at 10 AP")

	unit.current_ap = 8
	module.on_turn_end(context)
	assert(unit.current_ap == 6, "Excess AP must be cleared after the burst turn")
	assert(module.get_temporary_ap_max_bonus(context) == 0, "Burst cap must end with the turn")

	print("Rogue reserve AP validation passed.")
	quit()
