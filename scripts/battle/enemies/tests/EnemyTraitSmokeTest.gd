extends SceneTree

const EnemyTraitSystemScript = preload("res://scripts/battle/enemies/EnemyTraitSystem.gd")
const UnitDataCsvLoaderScript = preload("res://scripts/units/UnitDataCsvLoader.gd")
const SkillDataCsvLoaderScript = preload("res://scripts/units/SkillDataCsvLoader.gd")

const UNIT_DATA_CSV := "res://resources/units/unit_data.csv"

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_catalog_and_aliases()
	_check_damage_relations()
	_check_surface_affinity()
	_check_skill_tags()
	_check_unit_loader_integration()
	if _failures.is_empty():
		print("[EnemyTraitSmokeTest] PASS")
		quit(0)
		return
	for failure in _failures:
		push_error("[EnemyTraitSmokeTest] %s" % failure)
	quit(1)


func _check_catalog_and_aliases() -> void:
	var fire := EnemyTraitProfileCatalog.load_profile("enemy_cinder_mote")
	var machine := EnemyTraitProfileCatalog.load_profile("enemy_resonance_core")
	var humanoid := EnemyTraitProfileCatalog.load_profile("enemy_warrior")
	_check(fire != null and fire.trait_id == "fire_elemental", "future fire units resolve through aliases")
	_check(machine != null and machine.creature_type == "mechanical", "resonance core resolves as mechanical")
	_check(humanoid != null and humanoid.creature_type == "humanoid", "existing humanoids resolve to neutral profile")
	var isolated := EnemyTraitProfileCatalog.load_profile("enemy_cinder_mote")
	if fire != null and isolated != null:
		fire.weakness_multiplier = 9.0
		_check(not is_equal_approx(isolated.weakness_multiplier, 9.0), "catalog returns isolated profile instances")


func _check_damage_relations() -> void:
	var fire := EnemyTraitProfileCatalog.load_profile("fire_elemental")
	var machine := EnemyTraitProfileCatalog.load_profile("mechanical")
	var resisted := EnemyTraitSystemScript.evaluate_damage(fire, 100, ["fire"])
	var weak := EnemyTraitSystemScript.evaluate_damage(fire, 100, ["water"])
	var normal := EnemyTraitSystemScript.evaluate_damage(fire, 100, ["physical"])
	var overloaded := EnemyTraitSystemScript.evaluate_damage(machine, 100, ["lightning"])
	_check(int(resisted.damage) == 60 and resisted.relation == "resist", "fire elemental resists fire at 60 percent")
	_check(int(weak.damage) == 135 and weak.relation == "weak", "fire elemental takes 135 percent water damage")
	_check(int(normal.damage) == 100 and normal.relation == "normal", "unrelated damage remains unchanged")
	_check(int(overloaded.damage) == 135 and overloaded.relation == "weak", "mechanical trait is weak to lightning")


func _check_surface_affinity() -> void:
	var fire := EnemyTraitProfileCatalog.load_profile("fire_elemental")
	_check(fire.immune_surface_damage_ids.has("fire"), "fire elemental declares fire-surface immunity")
	_check(fire.wet_suppresses_surface_affinity, "wet suppresses fire elemental surface affinity")
	var electrified_tags := EnemyTraitSystemScript.get_surface_damage_tags("electrified_water")
	_check(electrified_tags.has("lightning") and electrified_tags.has("water"), "electrified water exposes both semantic tags")


func _check_skill_tags() -> void:
	var fireball := SkillDataCsvLoaderScript.load_skill("mage_fireball")
	var frost := SkillDataCsvLoaderScript.load_skill("mage_frost_fan")
	var thunder := SkillDataCsvLoaderScript.load_skill("mage_thunder_lance")
	var push := SkillDataCsvLoaderScript.load_skill("warrior_push")
	_check(fireball != null and fireball.effect_tags.has("fire"), "fire damage type becomes a runtime tag")
	_check(frost != null and frost.effect_tags.has("ice"), "ice damage type becomes a runtime tag")
	_check(thunder != null and thunder.effect_tags.has("lightning"), "lightning damage type becomes a runtime tag")
	_check(push != null and push.effect_tags.has("impact") and push.effect_tags.has("push"), "CSV effect tags merge with runtime tags")


func _check_unit_loader_integration() -> void:
	var units := UnitDataCsvLoaderScript.load_units(UNIT_DATA_CSV)
	var resonance: UnitData = units.get("enemy_resonance_core")
	var warrior: UnitData = units.get("enemy_warrior")
	_check(resonance != null and resonance.enemy_trait_profile != null, "CSV enemy receives a trait profile")
	_check(resonance != null and resonance.creature_type == "mechanical", "trait profile supplies missing creature type")
	_check(resonance != null and resonance.combat_role == "core" and resonance.threat_tier == "elite", "CSV keeps resonance encounter identity")
	_check(warrior != null and warrior.creature_type == "humanoid", "existing warrior receives humanoid identity")
	_check(warrior != null and warrior.combat_role == "pressure" and warrior.threat_tier == "standard", "CSV keeps warrior encounter identity")
	var required_new_enemy_ids := [
		"enemy_goblin_minion", "enemy_boar", "enemy_cinder_mote", "enemy_cinder_warden", "enemy_cinder_caller",
		"enemy_swamp_whelp", "enemy_swamp_hunter", "enemy_clockwork_sentinel", "enemy_skeleton", "enemy_skeleton_priest",
		"enemy_mist_wraith", "enemy_spore_pod", "enemy_spore_shepherd", "enemy_ice_shell", "enemy_earthvein_guard",
	]
	for enemy_id in required_new_enemy_ids:
		var new_enemy: UnitData = units.get(enemy_id)
		_check(new_enemy != null and new_enemy.enemy_trait_profile != null, "planned enemy data and trait load: %s" % enemy_id)
	for unit_id in units:
		var data: UnitData = units[unit_id]
		if data != null and data.team == 1:
			_check(data.enemy_trait_profile != null, "all current enemy units have trait profiles: %s" % unit_id)


func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures.append(label)
