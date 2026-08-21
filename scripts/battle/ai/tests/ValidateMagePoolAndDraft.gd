extends SceneTree

const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")

const OFFICIAL_MAGE_SKILLS := [
	"mage_fireball",
	"mage_frost_fan",
	"mage_thunder_lance",
	"mage_teleport",
	"mage_flame_resonance",
	"mage_ice_crystal_shatter",
	"mage_lightning_grid_lock",
	"mage_molten_core_bombardment",
	"mage_ice_coffin",
	"mage_thunder_prison_pressure",
]
const RETIRED_MAGE_SKILLS := [
	"mage_steam_veil",
	"mage_ice_bridge",
	"mage_delayed_detonation",
	"mage_tempest_drop",
	"mage_phase_mortar",
]

func _init() -> void:
	_validate()

func _validate() -> void:
	assert(load("res://scripts/roguelite/RogueliteRun.gd") != null, "RogueliteRun failed to compile")
	assert(load("res://scripts/ui/PartyLoadoutOverlay.gd") != null, "Party loadout UI failed to compile")
	var run_source := FileAccess.get_file_as_string("res://scripts/roguelite/RogueliteRun.gd")
	assert(run_source.contains("\"mage\": [\"mage_fireball\", \"mage_frost_fan\", \"mage_thunder_lance\"]"), "Mage starting candidates are missing")
	assert(run_source.contains("func get_party_skill_slots"), "Party skill slot query is missing")
	assert(run_source.contains("if slots.size() >= 1:"), "New runs must reserve slots after one base skill")

	var draft_text := FileAccess.get_file_as_string("res://resources/roguelite/roguelite_draft_entries.csv")
	for skill_id in OFFICIAL_MAGE_SKILLS:
		assert(SkillDataCsvLoader.load_skill(skill_id) != null, "Missing official mage data: %s" % skill_id)
		assert(draft_text.contains(",%s," % skill_id), "Official mage skill missing from draft: %s" % skill_id)
	for skill_id in RETIRED_MAGE_SKILLS:
		assert(not draft_text.contains(",%s," % skill_id), "Retired mage skill remains in the draft: %s" % skill_id)
	print("Mage pool and starter-draft validation passed.")
	quit()
