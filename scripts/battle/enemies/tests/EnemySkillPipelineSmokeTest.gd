extends SceneTree

const UnitDataCsvLoaderScript = preload("res://scripts/units/UnitDataCsvLoader.gd")
const SkillDataCsvLoaderScript = preload("res://scripts/units/SkillDataCsvLoader.gd")
const TrapStageModuleScript = preload("res://scripts/battle/skills/modules/TrapStageModule.gd")
const ContextScript = preload("res://scripts/battle/skills/modules/SkillExecutionContext.gd")

class FakeGrid extends RefCounted:
	var units: Dictionary = {}
	func get_unit_on_cell(cell: Vector2i): return units.get(cell, null)

class FakeManager extends RefCounted:
	var iso_grid = FakeGrid.new()
	var _skill_runtime_context: Dictionary = {}
	var round_number := 0

class FakeUnit extends RefCounted:
	var is_alive := true
	var data := UnitData.new()
	var grid_pos := Vector2i.ZERO
	func show_status_text(_text: String, _color: Color) -> void: pass

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var encounter := load("res://resources/levels/enemy_skill_pipeline_level.tres") as LevelConfigData
	assert(encounter != null and encounter.player_spawns.size() == 4 and encounter.enemy_spawns.size() == 5)
	var fire_water := load("res://resources/levels/enemy_fire_water_level.tres") as LevelConfigData
	var machine := load("res://resources/levels/enemy_machine_level.tres") as LevelConfigData
	var second_wave := load("res://resources/levels/enemy_second_wave_level.tres") as LevelConfigData
	assert(fire_water != null and fire_water.enemy_spawns.size() == 5)
	assert(machine != null and machine.enemy_spawns.size() == 5)
	assert(second_wave != null and second_wave.enemy_spawns.size() == 7)
	var units := UnitDataCsvLoaderScript.load_units("res://resources/units/unit_data.csv")
	assert(_has_skill(units["enemy_warrior"], "skill.enemy_warrior_heavy_charge.name"))
	assert(_has_skill(units["enemy_goblin_shieldbearer"], "skill.enemy_warrior_guard.name"))
	assert(_has_skill(units["enemy_trap_thrower"], "skill.enemy_trap_push.name"))
	assert(_has_skill(units["enemy_trap_thrower"], "skill.enemy_trap_heavy_throw.name"))
	assert(_has_skill(units["enemy_skeleton_priest"], "skill.enemy_raise_dead.name"))
	assert(_has_skill(units["enemy_spore_shepherd"], "skill.enemy_spore_mud.name"))
	var push = SkillDataCsvLoaderScript.load_skill("enemy_trap_push")
	var heave = SkillDataCsvLoaderScript.load_skill("enemy_trap_heavy_throw")
	assert(push != null and push.implementation_status == SkillData.ImplementationStatus.COMPLETE and push.effects.size() == 2)
	assert(heave != null and heave.implementation_status == SkillData.ImplementationStatus.COMPLETE and heave.effects.size() == 2)
	var raise_dead = SkillDataCsvLoaderScript.load_skill("enemy_raise_dead")
	var spore_mud = SkillDataCsvLoaderScript.load_skill("enemy_spore_mud")
	assert(raise_dead != null and raise_dead.implementation_status == SkillData.ImplementationStatus.COMPLETE and raise_dead.effects.size() == 1)
	assert(spore_mud != null and spore_mud.implementation_status == SkillData.ImplementationStatus.COMPLETE and spore_mud.effects.size() == 2)
	var manager := FakeManager.new()
	var caster := FakeUnit.new()
	caster.data.team = 1
	var target := FakeUnit.new()
	target.data.team = 0
	target.grid_pos = Vector2i(1, 0)
	manager.iso_grid.units[target.grid_pos] = target
	var setup_context := ContextScript.new()
	setup_context.manager = manager
	setup_context.caster = caster
	setup_context.target_cell = target.grid_pos
	var setup: TrapStageModule = push.effects[0]
	var execute: TrapStageModule = heave.effects[0]
	assert(execute.filter_targetable_cells(setup_context, [target.grid_pos]).is_empty())
	setup.execute(setup_context)
	assert(execute.filter_targetable_cells(setup_context, [target.grid_pos]).is_empty())
	manager.round_number = 1
	assert(not execute.filter_targetable_cells(setup_context, [target.grid_pos]).is_empty())
	execute.execute(setup_context)
	assert(execute.filter_targetable_cells(setup_context, [target.grid_pos]).is_empty())
	print("[EnemySkillPipelineSmokeTest] PASS")
	quit(0)

func _has_skill(data: UnitData, name_key: String) -> bool:
	for skill in data.skills:
		if skill != null and skill.skill_name_key == name_key:
			return true
	return false
