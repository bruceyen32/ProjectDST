extends SceneTree

const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")
const SkillExecutor = preload("res://scripts/battle/skills/SkillExecutor.gd")

func _init() -> void:
	for skill_id in ["mage_teleport", "mage_flame_resonance", "mage_ice_crystal_shatter", "mage_lightning_grid_lock"]:
		var skill = SkillDataCsvLoader.load_skill(skill_id)
		assert(skill != null, "Missing mage mid skill: %s" % skill_id)
		assert(skill.implementation_status == SkillData.ImplementationStatus.COMPLETE, "%s is not COMPLETE" % skill_id)
		assert(not skill.effects.is_empty(), "%s has no module recipe" % skill_id)
	var teleport = SkillDataCsvLoader.load_skill("mage_teleport")
	assert(SkillExecutor.is_two_phase_skill(teleport), "Teleport must use the modular two-phase contract")
	print("Mage mid skill validation passed.")
	quit()
