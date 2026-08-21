extends SceneTree

const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")
const SkillTestBattleScene = preload("res://scenes/battle/SkillTestBattleScene.tscn")

func _init() -> void:
	assert(SkillTestBattleScene != null)
	for skill_id in ["mage_fireball", "mage_frost_fan", "mage_thunder_lance"]:
		var skill = SkillDataCsvLoader.load_skill(skill_id)
		assert(skill != null, "Missing mage starter skill: %s" % skill_id)
		assert(skill.implementation_status == SkillData.ImplementationStatus.COMPLETE, "%s is not COMPLETE" % skill_id)
		assert(not skill.effects.is_empty(), "%s has no module recipe" % skill_id)
		if skill_id == "mage_frost_fan":
			assert(skill.front_sweep_depth == 2, "Frost Fan must use two forward rows")
	print("Mage starter skill validation passed.")
	quit()
