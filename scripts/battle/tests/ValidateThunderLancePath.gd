extends SceneTree

const HexGridScript = preload("res://scripts/battle/HexGrid.gd")
const TargetingSystem = preload("res://scripts/battle/TargetingSystem.gd")

class TestManager:
	var hex_grid

func _init() -> void:
	var grid = HexGridScript.new()
	grid.map_radius = 10
	var manager := TestManager.new()
	manager.hex_grid = grid
	var origin := Vector2i.ZERO
	var selected := Vector2i(2, 1)
	var cells: Array = TargetingSystem.get_line_skill_cells(
		manager,
		origin,
		selected,
		6,
		1,
		SkillData.LinePathMode.TARGET_SHORTEST_EXTEND
	)
	assert(cells.size() == 6, "Thunder Lance must extend to maximum range")
	assert(cells.has(selected), "Thunder Lance must pass through the selected cell")
	assert(HexGridScript.hex_distance(origin, cells[-1]) == 6, "Thunder Lance endpoint must be at maximum range")
	var expected: Array = grid.get_line_cells(origin, cells[-1])
	expected.remove_at(0)
	assert(cells == expected, "Thunder Lance must be one consistent shortest line to its extended endpoint")
	print("Thunder Lance path validation passed.")
	quit()
