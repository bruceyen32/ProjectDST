extends SceneTree

const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")
const SkillDataScript = preload("res://scripts/units/SkillData.gd")

const MAGE_STUB_IDS := [
	"mage_frost_fan",
	"mage_flame_resonance",
	"mage_ice_crystal_shatter",
	"mage_lightning_grid_lock",
	"mage_molten_core_bombardment",
	"mage_ice_coffin",
	"mage_thunder_prison_pressure",
]

func _init() -> void:
	for skill_id in MAGE_STUB_IDS:
		var skill = SkillDataCsvLoader.load_skill(skill_id)
		assert(skill != null, "Failed to load %s" % skill_id)
		assert(skill.implementation_status == SkillDataScript.ImplementationStatus.STUB, "%s must remain STUB" % skill_id)
		assert(skill.skill_name_key == "skill.%s.name" % skill_id, "%s has incorrect name key" % skill_id)
		assert(skill.description_key == "skill.%s.desc" % skill_id, "%s has incorrect description key" % skill_id)
		assert(skill.effects.is_empty(), "%s must not have executable effects before its implementation phase" % skill_id)
	print("Mage STUB validation passed (%d skills)." % MAGE_STUB_IDS.size())
	quit()
