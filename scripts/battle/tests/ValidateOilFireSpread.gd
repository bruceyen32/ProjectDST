extends SceneTree

const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")
const HexGridScript = preload("res://scripts/battle/HexGrid.gd")

class TestHexGrid:
	extends HexGridScript

	func draw_base_map() -> void:
		pass


class MockManager:
	extends RefCounted
	var hex_grid
	var iso_grid = null


func _init() -> void:
	var grid = TestHexGrid.new()
	grid.map_radius = 5
	var manager = MockManager.new()
	manager.hex_grid = grid
	var oil_origin := Vector2i.ZERO
	var connected_oil := oil_origin + HexGridScript.DIRS[1]
	var isolated_oil := Vector2i(-3, 0)
	grid.set_cell_surface(oil_origin + HexGridScript.DIRS[0], "fire")
	grid.set_cell_surface(oil_origin, "oil")
	grid.set_cell_surface(connected_oil, "oil")
	grid.set_cell_surface(isolated_oil, "oil")
	var ignited_oils: Array = SurfaceSystem.ignite_oils_touching_fire(manager, [oil_origin])
	assert(ignited_oils.size() == 2, "Oil touching fire must ignite its full connected patch")
	assert(grid.get_cell_surface_id(oil_origin) == "fire")
	assert(grid.get_cell_surface_id(connected_oil) == "fire")
	assert(grid.get_cell_surface_id(isolated_oil) == "oil", "Disconnected oil must not ignite")
	grid.free()
	print("Oil-fire spread validation passed.")
	quit()
