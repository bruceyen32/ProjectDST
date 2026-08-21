extends SceneTree

const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")

const EXPECTED := {
	"rogue_tar_flask": [1, 2, 4],
	"rogue_ambush_stab": [2, 1, 1],
	"rogue_shadow_feint": [1, 2, 2],
	"rogue_mist_step": [1, 1, 4],
	"rogue_hunter_mark": [1, 2, 4],
	"rogue_silent_cut": [2, 2, 1],
	"rogue_mist_barrage": [3, 3, 1],
	"rogue_throat_execution": [3, 4, 1],
	"rogue_night_return": [1, 4, 0],
}

func _init() -> void:
	for skill_id in EXPECTED:
		var skill = SkillDataCsvLoader.load_skill(skill_id)
		assert(skill != null, "Missing rogue skill: %s" % skill_id)
		assert(skill.implementation_status == SkillData.ImplementationStatus.COMPLETE, "%s is not COMPLETE" % skill_id)
		assert(not skill.effects.is_empty(), "%s has no module recipe" % skill_id)
		var values: Array = EXPECTED[skill_id]
		assert(skill.ap_cost == int(values[0]), "%s AP mismatch" % skill_id)
		assert(skill.cooldown_turns == int(values[1]), "%s cooldown mismatch" % skill_id)
		assert(skill.range == int(values[2]), "%s range mismatch" % skill_id)

	var tar = SkillDataCsvLoader.load_skill("rogue_tar_flask")
	assert(tar.area_radius == 1 and tar.effects[0] is SurfacePaintModule)
	assert(tar.effects[0].surface_id == "oil" and tar.effects[0].duration_rounds == 2)
	var ambush = SkillDataCsvLoader.load_skill("rogue_ambush_stab")
	assert(ambush.effects[0] is RogueSingleTargetModule)
	assert(ambush.effects[0].mode == RogueSingleTargetModule.Mode.AMBUSH_STAB)
	var mist_step = SkillDataCsvLoader.load_skill("rogue_mist_step")
	assert(mist_step.effects[0] is RogueDashModule)
	assert(mist_step.effects[0].normal_range == 2 and mist_step.effects[0].steam_range == 4)
	var execution = SkillDataCsvLoader.load_skill("rogue_throat_execution")
	assert(execution.effects[0] is RogueSingleTargetModule)
	assert(execution.effects[0].mode == RogueSingleTargetModule.Mode.THROAT_EXECUTION)
	print("Rogue skill resource validation passed.")
	quit()
