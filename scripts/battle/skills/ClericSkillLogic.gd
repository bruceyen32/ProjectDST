extends RefCounted

static func execute(_manager, _caster, _skill, _target_cell: Vector2i) -> bool:
	return false

static func process_post_hit(_manager, _caster, _skill, _target) -> void:
	return

static func filter_targetable_cells(_manager, _caster, _skill, cells: Array) -> Array:
	return cells

static func advance_round(_manager) -> void:
	return

static func clear_all_state(_manager) -> void:
	return

static func clear_unit_state(_manager, _unit) -> void:
	return

static func execute_pre_damage(_manager, _caster, _skill, _target_cell: Vector2i, _affected_cells: Array) -> void:
	return
