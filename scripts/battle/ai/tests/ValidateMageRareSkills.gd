extends SceneTree

const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")

func _init() -> void:
	for skill_id in ["mage_molten_core_bombardment", "mage_ice_coffin", "mage_thunder_prison_pressure"]:
		var skill = SkillDataCsvLoader.load_skill(skill_id)
		assert(skill != null, "Missing mage rare skill: %s" % skill_id)
		assert(skill.implementation_status == SkillData.ImplementationStatus.COMPLETE, "%s is not COMPLETE" % skill_id)
		assert(not skill.effects.is_empty(), "%s has no module recipe" % skill_id)
	print("Mage rare skill validation passed.")
	quit()
