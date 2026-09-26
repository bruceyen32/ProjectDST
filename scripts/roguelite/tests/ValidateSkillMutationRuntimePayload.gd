extends SceneTree

const RuntimePayloadApplier = preload("res://scripts/battle/runtime/BattleRuntimePayloadApplier.gd")
const SkillDataCsvLoaderScript = preload("res://scripts/units/SkillDataCsvLoader.gd")

class RuntimeScene:
	extends Node
	var _unit_data_by_id: Dictionary = {}
	var SkillDataCsvLoader = SkillDataCsvLoaderScript

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene := RuntimeScene.new()
	get_root().add_child(scene)
	var base_fireball = SkillDataCsvLoaderScript.load_skill("mage_fireball")
	var base_frost = SkillDataCsvLoaderScript.load_skill("mage_frost_fan")
	var base_thunder = SkillDataCsvLoaderScript.load_skill("mage_thunder_lance")
	var mage = preload("res://scripts/units/UnitDataCsvLoader.gd").load_units("res://resources/units/unit_data.csv")["player_mage"].duplicate(true)
	scene._unit_data_by_id["player_mage"] = mage
	RuntimePayloadApplier.apply_runtime_party_unit_states(scene, {
		"player_mage": {
			"bonus_skill_ids": ["mage_fireball", "mage_frost_fan", "mage_thunder_lance"],
			"skill_mutation_ids": {
				"mage_fireball": ["fireball_scatter", "fireball_hot_core"],
				"mage_frost_fan": ["frost_extended_fan", "frost_sharp_crystal"],
				"mage_thunder_lance": ["thunder_focus", "thunder_long_conductor"],
			},
		}
	})
	var skills: Array = scene._unit_data_by_id["player_mage"].skills
	var fireball = skills[0]
	assert(fireball.area_radius == 1, "fireball_scatter must survive battle payload reconstruction")
	assert(fireball.base_damage == base_fireball.base_damage + 14 and fireball.cooldown_turns == base_fireball.cooldown_turns + 1, "stacked fireball mutation stats must survive reconstruction")
	assert((fireball.get_meta("roguelite_mutation_ids", []) as Array).has("fireball_hot_core"), "mutation metadata must survive reconstruction")
	var frost = skills[1]
	assert(frost.range == base_frost.range + 1 and frost.front_sweep_depth == base_frost.front_sweep_depth + 1 and frost.base_damage == base_frost.base_damage + 6 and frost.get_meta("roguelite_mutation_ids", []).has("frost_sharp_crystal"), "frost mutations must survive reconstruction")
	var thunder = skills[2]
	assert(thunder.base_damage == base_thunder.base_damage + 8 and thunder.range == base_thunder.range + 2 and thunder.cooldown_turns == base_thunder.cooldown_turns + 1 and thunder.get_meta("roguelite_mutation_ids", []).has("thunder_focus"), "thunder mutations must survive reconstruction")
	_validate_all_core_mutations(scene, mage)
	scene.queue_free()
	print("ValidateSkillMutationRuntimePayload: PASS")
	quit(0)

func _validate_all_core_mutations(scene: RuntimeScene, template_unit) -> void:
	var run = get_root().get_node("RogueliteRun")
	for raw_skill_id in run.CORE_MUTATIONS.keys():
		var skill_id := String(raw_skill_id)
		var base_skill = SkillDataCsvLoaderScript.load_skill(skill_id)
		assert(base_skill != null, "%s base skill must load" % skill_id)
		var mutation_ids: Array[String] = []
		var expected := {"range": base_skill.range, "area": base_skill.area_radius, "damage": base_skill.base_damage, "knockback": base_skill.knockback_force, "cooldown": base_skill.cooldown_turns, "ap": base_skill.ap_cost, "sweep_depth": base_skill.front_sweep_depth}
		for raw_mutation in run.CORE_MUTATIONS[skill_id]:
			var mutation: Dictionary = raw_mutation
			mutation_ids.append(String(mutation.get("id", "")))
			expected["range"] += int(mutation.get("range", 0)); expected["area"] += int(mutation.get("area", 0)); expected["damage"] += int(mutation.get("damage", 0)); expected["knockback"] += int(mutation.get("knockback", 0)); expected["cooldown"] = maxi(0, int(expected.cooldown) + int(mutation.get("cooldown", 0))); expected["ap"] = maxi(0, int(expected.ap) + int(mutation.get("ap", 0))); expected["sweep_depth"] += int(mutation.get("sweep_depth", 0))
		scene._unit_data_by_id["test"] = template_unit.duplicate(true)
		RuntimePayloadApplier.apply_runtime_party_unit_states(scene, {"test": {"bonus_skill_ids": [skill_id], "skill_mutation_ids": {skill_id: mutation_ids}}})
		var rebuilt = scene._unit_data_by_id["test"].skills[0]
		assert(rebuilt.range == expected.range and rebuilt.area_radius == expected.area and rebuilt.base_damage == expected.damage, "%s range/area/damage mutations must survive" % skill_id)
		assert(rebuilt.knockback_force == expected.knockback and rebuilt.cooldown_turns == expected.cooldown and rebuilt.ap_cost == expected.ap and rebuilt.front_sweep_depth == expected.sweep_depth, "%s knockback/cooldown/AP/pattern mutations must survive" % skill_id)
		assert((rebuilt.get_meta("roguelite_mutation_ids", []) as Array).size() == mutation_ids.size(), "%s mutation metadata must survive" % skill_id)
