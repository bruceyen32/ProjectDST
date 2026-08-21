extends SceneTree

const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")

const OFFICIAL_ROGUE_SKILLS := [
	"rogue_tar_flask",
	"rogue_ambush_stab",
	"rogue_shadow_feint",
	"rogue_veil_reserve",
	"rogue_mist_step",
	"rogue_hunter_mark",
	"rogue_silent_cut",
	"rogue_mist_barrage",
	"rogue_throat_execution",
	"rogue_night_return",
]

const RETIRED_ROGUE_SKILLS := [
	"rogue_hook_pull", "rogue_shadow_stab", "rogue_poison_edge",
	"rogue_oil_skate", "rogue_chain_drag", "rogue_wire_trip",
	"rogue_shadow_exchange", "rogue_predator_arc", "rogue_night_harvest",
]

func _init() -> void:
	for skill_id in OFFICIAL_ROGUE_SKILLS:
		var skill := SkillDataCsvLoader.load_skill(skill_id)
		assert(skill != null, "Missing rogue skill: %s" % skill_id)
		assert(skill.implementation_status == SkillData.ImplementationStatus.COMPLETE, "%s is not COMPLETE" % skill_id)
		assert(not skill.effects.is_empty(), "%s has no modular recipe" % skill_id)

	var reserve := SkillDataCsvLoader.load_skill("rogue_veil_reserve")
	assert(reserve.ap_cost == 0, "Veil Reserve must cost 0 AP")
	assert(reserve.cooldown_turns >= 3, "Veil Reserve must be a mid-tier commitment")
	assert(int(reserve.effects[0].maximum_reserved_ap) == 6, "Veil Reserve must store at most 6 AP")
	assert(int(reserve.effects[0].maximum_total_ap) == 10, "Veil Reserve burst cap must be 10 AP")

	var tar := SkillDataCsvLoader.load_skill("rogue_tar_flask")
	assert(tar.target_type == SkillData.TargetType.AREA and tar.area_radius == 1, "Tar Flask must paint a small radius-1 area")
	assert(tar.base_damage == 0 and tar.damage_multiplier == 0.0, "Tar Flask must not be a damage AoE")

	for skill_id in ["rogue_ambush_stab", "rogue_silent_cut", "rogue_mist_barrage", "rogue_throat_execution"]:
		var attack := SkillDataCsvLoader.load_skill(skill_id)
		assert(attack.target_type == SkillData.TargetType.SINGLE_ENEMY, "%s must remain single-target" % skill_id)
		assert(attack.area_radius == 0, "%s must not gain an AoE radius" % skill_id)

	var draft_text := FileAccess.get_file_as_string("res://resources/roguelite/roguelite_draft_entries.csv")
	for skill_id in OFFICIAL_ROGUE_SKILLS:
		assert(draft_text.contains(",%s," % skill_id), "Official rogue skill missing from draft: %s" % skill_id)
	for skill_id in RETIRED_ROGUE_SKILLS:
		assert(not draft_text.contains(",%s," % skill_id), "Retired rogue skill remains in draft: %s" % skill_id)

	var run_source := FileAccess.get_file_as_string("res://scripts/roguelite/RogueliteRun.gd")
	assert(run_source.contains("\"rogue\": [\"rogue_tar_flask\", \"rogue_ambush_stab\", \"rogue_shadow_feint\"]"), "Rogue starter candidates are incorrect")
	assert(load("res://scripts/battle/StealthSystem.gd") != null, "StealthSystem failed to compile")
	print("Rogue skill rework validation passed.")
	quit()
