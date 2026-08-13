extends SceneTree

const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")
const IsoGridScript = preload("res://scripts/battle/IsoGrid.gd")
const HexGridScript = preload("res://scripts/battle/HexGrid.gd")

func _init() -> void:
	assert(SurfaceSystem.resolve_surface_reaction("water", "fire") == "steam")
	assert(SurfaceSystem.resolve_surface_reaction("fire", "water") == "steam")
	assert(SurfaceSystem.resolve_surface_reaction("electrified_water", "fire") == "steam")
	assert(SurfaceSystem.resolve_surface_reaction("ice", "fire") == "water")
	assert(SurfaceSystem.resolve_surface_reaction("fire", "ice") == "water")
	assert(IsoGridScript != null)
	assert(HexGridScript != null)
	print("Mage surface foundation validation passed.")
	quit()
