## RogueSkillState.gd — 新版盜賊技能間的輕量狀態交換。
##
## 印記、刺殺破綻與夜幕歸返都只是個別技能明寫的效果，不是可累積的
## 職業資源。狀態放在 BattleManager 既有的 runtime context，讓不同
## SkillData 資源中的模組可以安全地交換資料。

class_name RogueSkillState
extends RefCounted

const GameText = preload("res://scripts/localization/GameText.gd")

const MARKS_KEY := "rogue_hunter_marks_by_target"
const OPENINGS_KEY := "rogue_assassination_openings_by_target"
const NIGHT_RETURN_KEY := "rogue_night_return_ready_by_caster"

static func apply_hunter_mark(manager, caster, target) -> void:
	if not _valid_pair(manager, caster, target):
		return
	var marks := _state_map(manager, MARKS_KEY)
	marks[target.get_instance_id()] = caster.get_instance_id()
	target.show_status_text(
		GameText.text("battle.status.hunter_mark", "Hunter Mark"),
		Color(0.92, 0.32, 0.28, 1.0)
	)

static func has_hunter_mark(manager, caster, target) -> bool:
	return _has_owned_target_state(manager, MARKS_KEY, caster, target)

static func consume_hunter_mark(manager, caster, target) -> bool:
	return _consume_owned_target_state(manager, MARKS_KEY, caster, target)

static func apply_assassination_opening(manager, caster, target) -> void:
	if not _valid_pair(manager, caster, target):
		return
	var openings := _state_map(manager, OPENINGS_KEY)
	openings[target.get_instance_id()] = caster.get_instance_id()
	target.show_status_text(
		GameText.text("battle.status.assassination_opening", "Assassination Opening"),
		Color(0.78, 0.5, 0.96, 1.0)
	)

static func has_assassination_opening(manager, caster, target) -> bool:
	return _has_owned_target_state(manager, OPENINGS_KEY, caster, target)

static func consume_assassination_opening(manager, caster, target) -> bool:
	return _consume_owned_target_state(manager, OPENINGS_KEY, caster, target)

static func arm_night_return(manager, caster, skill_name_key: String) -> void:
	if manager == null or caster == null or not is_instance_valid(caster):
		return
	var ready := _state_map(manager, NIGHT_RETURN_KEY)
	ready[caster.get_instance_id()] = {"skill_name_key": skill_name_key}
	caster.show_status_text(
		GameText.text("battle.status.night_return", "Night Return"),
		Color(0.48, 0.4, 0.82, 1.0)
	)

static func clear_night_return(manager, caster) -> void:
	if manager == null or caster == null or not is_instance_valid(caster):
		return
	_state_map(manager, NIGHT_RETURN_KEY).erase(caster.get_instance_id())

static func resolve_night_return_on_kill(manager, caster, kill_cell: Vector2i) -> bool:
	if manager == null or caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return false
	var ready := _state_map(manager, NIGHT_RETURN_KEY)
	var caster_id: int = caster.get_instance_id()
	if not ready.has(caster_id):
		return false
	var payload: Dictionary = ready.get(caster_id, {}) as Dictionary
	ready.erase(caster_id)

	_apply_stealth(manager, caster)
	if caster.data != null:
		# 一份 move_rate 配額等於一個 AP 所能購買的移動量；只在本回合有效。
		caster.movement_buffer += maxi(1, int(caster.data.move_rate))
	caster.show_status_text(
		GameText.text("battle.status.free_move", "Free Move"),
		Color(0.52, 0.84, 1.0, 1.0)
	)

	if _is_steam_cell(manager, kill_cell):
		_reduce_other_cooldowns(caster, String(payload.get("skill_name_key", "")), 1)
	return true

static func grant_ap(manager, caster, amount: int) -> int:
	if amount <= 0 or manager == null or caster == null or not is_instance_valid(caster) or caster.data == null:
		return 0
	var maximum := int(caster.data.max_ap)
	if manager.has_method("get_effective_max_ap"):
		maximum = int(manager.get_effective_max_ap(caster))
	var old_ap := int(caster.current_ap)
	caster.current_ap = clampi(old_ap + amount, 0, maximum)
	if caster.current_ap != old_ap:
		manager.EventBus.unit_ap_changed.emit(caster, old_ap, caster.current_ap)
	return int(caster.current_ap) - old_ap

static func is_steam_cell(manager, cell: Vector2i) -> bool:
	return _is_steam_cell(manager, cell)

static func is_stealthed(manager, unit) -> bool:
	if manager == null or unit == null or not is_instance_valid(unit):
		return false
	if manager.has_method("is_unit_stealthed"):
		return bool(manager.is_unit_stealthed(unit))
	return false

static func apply_stealth(manager, unit, preserve_next_attack: bool = false) -> void:
	if manager == null or unit == null or not is_instance_valid(unit):
		return
	if manager.has_method("apply_stealth"):
		manager.apply_stealth(unit, preserve_next_attack)

static func remove_stealth(manager, unit) -> void:
	if manager == null or unit == null or not is_instance_valid(unit):
		return
	if manager.has_method("remove_stealth"):
		manager.remove_stealth(unit)

static func _valid_pair(manager, caster, target) -> bool:
	return manager != null \
		and caster != null and is_instance_valid(caster) \
		and target != null and is_instance_valid(target) and target.is_alive

static func _has_owned_target_state(manager, state_key: String, caster, target) -> bool:
	if not _valid_pair(manager, caster, target):
		return false
	return int(_state_map(manager, state_key).get(target.get_instance_id(), -1)) == caster.get_instance_id()

static func _consume_owned_target_state(manager, state_key: String, caster, target) -> bool:
	if not _has_owned_target_state(manager, state_key, caster, target):
		return false
	_state_map(manager, state_key).erase(target.get_instance_id())
	return true

static func _state_map(manager, state_key: String) -> Dictionary:
	if not manager._skill_runtime_context.has(state_key) \
		or typeof(manager._skill_runtime_context.get(state_key)) != TYPE_DICTIONARY:
		manager._skill_runtime_context[state_key] = {}
	return manager._skill_runtime_context[state_key] as Dictionary

static func _is_steam_cell(manager, cell: Vector2i) -> bool:
	if manager == null:
		return false
	if manager.has_method("is_steam_cell"):
		return bool(manager.is_steam_cell(cell))
	var grid = manager.hex_grid if "hex_grid" in manager and manager.hex_grid != null else manager.iso_grid
	return grid != null and grid.is_valid_cell(cell) and String(grid.get_cell_surface_id(cell)) == "steam"

static func _apply_stealth(manager, caster) -> void:
	apply_stealth(manager, caster, false)

static func _reduce_other_cooldowns(caster, excluded_skill_name_key: String, amount: int) -> void:
	if amount <= 0 or caster == null or not is_instance_valid(caster):
		return
	var to_clear: Array = []
	for key_variant in caster.skill_cooldowns.keys():
		var key := String(key_variant)
		if key == excluded_skill_name_key:
			continue
		var next_value := maxi(0, int(caster.skill_cooldowns.get(key_variant, 0)) - amount)
		if next_value <= 0:
			to_clear.append(key_variant)
		else:
			caster.skill_cooldowns[key_variant] = next_value
	for key_variant in to_clear:
		caster.skill_cooldowns.erase(key_variant)
