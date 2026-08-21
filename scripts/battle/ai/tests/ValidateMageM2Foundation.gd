extends SceneTree

const StatusSystem = preload("res://scripts/battle/StatusSystem.gd")
const StatusEffectModule = preload("res://scripts/battle/skills/modules/StatusEffectModule.gd")
const UnitTeleportModule = preload("res://scripts/battle/skills/modules/UnitTeleportModule.gd")

func _init() -> void:
	assert(StatusEffectModule._is_supported_status(StatusSystem.STATUS_FROZEN))
	assert(StatusEffectModule._is_supported_status(StatusSystem.STATUS_AP_MAX_PENALTY))
	assert(not StatusEffectModule._is_supported_status("not_a_status"))
	var teleport = UnitTeleportModule.new()
	assert(teleport.is_two_phase(null))
	assert(teleport.allow_allies and teleport.allow_enemies)
	print("Mage M2 foundation validation passed.")
	quit()
