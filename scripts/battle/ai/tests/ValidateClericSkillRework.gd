extends SceneTree

const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")
const BlessedWaterModuleScript = preload("res://scripts/battle/skills/modules/BlessedWaterModule.gd")
const RescuePullModuleScript = preload("res://scripts/battle/skills/modules/RescuePullModule.gd")
const FirstHitWardModuleScript = preload("res://scripts/battle/skills/modules/FirstHitWardModule.gd")
const CleanseSupportModuleScript = preload("res://scripts/battle/skills/modules/CleanseSupportModule.gd")
const TidalBenedictionModuleScript = preload("res://scripts/battle/skills/modules/TidalBenedictionModule.gd")
const TargetingSystem = preload("res://scripts/battle/TargetingSystem.gd")

const OFFICIAL_CLERIC_SKILLS := [
	"cleric_holy_mend",
	"cleric_sanctify_rain",
	"cleric_ap_tithe",
	"cleric_guiding_lift",
	"cleric_consecrated_lane",
	"cleric_vow_of_intercept",
	"cleric_last_light",
	"cleric_order_reset",
	"cleric_tidal_benediction",
]

class FakeManager:
	extends RefCounted
	var _skill_runtime_context: Dictionary = {}

class FakeUnit:
	extends RefCounted

class FakeTargetGrid:
	extends RefCounted
	func get_cells_in_range_8(origin: Vector2i, _range: int, minimum_range: int = 1) -> Array:
		return [origin] if minimum_range == 0 else []

class FakeTargetManager:
	extends RefCounted
	var hex_grid := FakeTargetGrid.new()
	var iso_grid = null
	func _get_effective_skill_range(skill) -> int:
		return skill.range
	func _is_ranged_skill(_skill) -> bool:
		return false
	func _skill_bypasses_generic_melee_height_filter(_caster, _skill) -> bool:
		return true

class FakeCaster:
	extends Node
	var grid_pos := Vector2i(3, 3)

func _init() -> void:
	_validate_resources()
	_validate_pool_contract()
	_validate_ap_discount()
	_validate_single_ally_self_targeting()
	print("Cleric skill rework validation passed.")
	quit()

func _validate_resources() -> void:
	assert(load("res://scripts/battle/BattleManager.gd") != null, "BattleManager failed to compile")
	assert(load("res://scripts/battle/SurfaceSystem.gd") != null, "SurfaceSystem failed to compile")
	assert(load("res://scripts/battle/CombatResolver.gd") != null, "CombatResolver failed to compile")
	for skill_id in OFFICIAL_CLERIC_SKILLS:
		var skill = SkillDataCsvLoader.load_skill(skill_id)
		assert(skill != null, "Missing cleric skill: %s" % skill_id)
		assert(skill.implementation_status == SkillData.ImplementationStatus.COMPLETE, "%s is not COMPLETE" % skill_id)
		assert(not skill.effects.is_empty(), "%s has no module recipe" % skill_id)

	var rain = SkillDataCsvLoader.load_skill("cleric_sanctify_rain")
	assert(_has_effect_type(rain, BlessedWaterModuleScript), "Sanctify Rain lacks BlessedWaterModule")
	var guiding = SkillDataCsvLoader.load_skill("cleric_guiding_lift")
	assert(_has_effect_type(guiding, RescuePullModuleScript), "Guiding Lift lacks RescuePullModule")
	var vow = SkillDataCsvLoader.load_skill("cleric_vow_of_intercept")
	assert(_has_effect_type(vow, FirstHitWardModuleScript), "Vow of Intercept lacks FirstHitWardModule")
	var last_light = SkillDataCsvLoader.load_skill("cleric_last_light")
	assert(_has_effect_type(last_light, RescuePullModuleScript), "Last Light lacks RescuePullModule")
	var order_reset = SkillDataCsvLoader.load_skill("cleric_order_reset")
	assert(_has_effect_type(order_reset, CleanseSupportModuleScript), "Order Reset lacks CleanseSupportModule")
	var tidal_benediction = SkillDataCsvLoader.load_skill("cleric_tidal_benediction")
	assert(_has_effect_type(tidal_benediction, TidalBenedictionModuleScript), "Tidal Benediction lacks TidalBenedictionModule")

func _validate_pool_contract() -> void:
	var run_source := FileAccess.get_file_as_string("res://scripts/roguelite/RogueliteRun.gd")
	assert(run_source.contains("\"cleric\": [\"cleric_holy_mend\", \"cleric_sanctify_rain\", \"cleric_ap_tithe\"]"), "Cleric starting candidates are missing")
	var draft_text := FileAccess.get_file_as_string("res://resources/roguelite/roguelite_draft_entries.csv")
	var debug_text := FileAccess.get_file_as_string("res://scripts/ui/DebugSkillPicker.gd")
	for skill_id in OFFICIAL_CLERIC_SKILLS:
		assert(draft_text.contains(",%s," % skill_id), "Official cleric skill missing from draft: %s" % skill_id)
		assert(debug_text.contains("\"%s\"" % skill_id), "Official cleric skill missing from Debug picker: %s" % skill_id)
	assert(not draft_text.contains(",cleric_clockwork_benediction,"), "Held Clockwork Benediction remains in draft")
	var cleric_debug_section := debug_text.get_slice("\"✝ 牧師\"", 1).get_slice("]", 0)
	assert(not cleric_debug_section.contains("cleric_clockwork_benediction"), "Held Clockwork Benediction remains in Debug picker")

func _validate_ap_discount() -> void:
	var manager := FakeManager.new()
	var unit := FakeUnit.new()
	var skill := SkillData.new()
	skill.ap_cost = 3
	manager._skill_runtime_context[CleanseSupportModuleScript.DISCOUNT_STATE_KEY] = {unit.get_instance_id(): 1}
	assert(CleanseSupportModuleScript.get_effective_skill_ap_cost(manager, unit, skill) == 2)
	CleanseSupportModuleScript.consume_skill_ap_discount(manager, unit)
	assert(CleanseSupportModuleScript.get_effective_skill_ap_cost(manager, unit, skill) == 3)
	skill.ap_cost = 1
	manager._skill_runtime_context[CleanseSupportModuleScript.DISCOUNT_STATE_KEY] = {unit.get_instance_id(): 1}
	assert(CleanseSupportModuleScript.get_effective_skill_ap_cost(manager, unit, skill) == 1, "AP discount must not reduce below 1")

func _validate_single_ally_self_targeting() -> void:
	var manager := FakeTargetManager.new()
	var caster := FakeCaster.new()
	var skill := SkillData.new()
	skill.range = 3
	skill.target_type = SkillData.TargetType.SINGLE_ALLY
	var cells := TargetingSystem.get_skill_targetable_cells(manager, caster, skill)
	assert(cells == [caster.grid_pos], "Single-ally skills must include the caster cell")
	caster.free()

func _has_effect_type(skill, script_resource: Script) -> bool:
	for effect in skill.effects:
		if is_instance_of(effect, script_resource):
			return true
	return false
