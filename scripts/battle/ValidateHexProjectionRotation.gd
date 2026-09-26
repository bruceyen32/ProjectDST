extends SceneTree

const HexGridScript = preload("res://scripts/battle/HexGrid.gd")
const GridDepthScript = preload("res://scripts/battle/GridDepth.gd")
const CameraControllerScript = preload("res://scripts/battle/MapCameraController.gd")

class TestHexGrid:
	extends HexGridScript

	var redraw_count: int = 0

	func draw_base_map() -> void:
		redraw_count += 1

class MockUnit:
	extends Node2D

	var refresh_steps: int = -1

	func refresh_hex_projection(steps: int) -> void:
		refresh_steps = steps

var _failures: Array[String] = []

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var grid := TestHexGrid.new()
	grid.name = "ProjectionGrid"
	grid.map_radius = 2
	grid.hex_size = 20.0
	grid.elevation_step = 14
	var tile_container := Node2D.new()
	tile_container.name = "TileContainer"
	grid.add_child(tile_container)
	var highlight_layer := Node2D.new()
	highlight_layer.name = "HighlightLayer"
	grid.add_child(highlight_layer)
	root.add_child(grid)

	var expected_directions: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 1),
		Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, -1),
		Vector2i(1, 0),
	]
	for step in range(expected_directions.size()):
		_check(HexGridScript.rotate_axial(Vector2i(1, 0), step) == expected_directions[step], "axial direction at step %d" % step)
	for step in range(6):
		for cell in grid.get_all_hexes():
			grid.projection_rotation_steps = step
			_check(
				grid.hex_to_world_at_projection_steps(cell, float(step)).is_equal_approx(grid.hex_to_world(cell)),
				"continuous projection matches discrete step %d for %s" % [step, cell]
			)
	grid.projection_rotation_steps = 0

	_validate_round_trip(grid, 0, true)
	_validate_polygon_picking(grid)

	var elevated_cell := Vector2i(1, 0)
	grid.set_hex_height(elevated_cell, 1)
	var original_positions: Dictionary = {}
	for cell in grid.get_all_hexes():
		original_positions[cell] = grid.hex_to_world(cell)
	_validate_round_trip(grid, 0)

	var unit := MockUnit.new()
	root.add_child(unit)
	grid.set_unit_on_cell(elevated_cell, unit)

	var highlight_cell := Vector2i(0, 1)
	var path_cells: Array = [Vector2i(-1, 0), Vector2i.ZERO, Vector2i(1, 0)]
	grid.highlight_hexes([highlight_cell], Color.WHITE)
	grid._on_cell_hovered(highlight_cell)
	grid.draw_path_preview(path_cells)

	var emitted_steps: Array[int] = []
	grid.projection_rotated.connect(func(steps: int): emitted_steps.append(steps))
	grid.rotate_projection(0)
	_check(grid.redraw_count == 0, "zero direction does not redraw")
	_check(emitted_steps.is_empty(), "zero direction does not emit")

	for expected_step in range(1, 7):
		grid.rotate_projection(1)
		var normalized_step := posmod(expected_step, 6)
		_check(grid.projection_rotation_steps == normalized_step, "positive rotation step %d" % expected_step)
		_check(GridDepthScript.current_hex_projection_steps == normalized_step, "depth projection step %d" % expected_step)
		_validate_round_trip(grid, normalized_step)
		_check(unit.position.is_equal_approx(grid.hex_to_world(elevated_cell)), "unit position at step %d" % normalized_step)
		_check(unit.refresh_steps == normalized_step, "unit refresh at step %d" % normalized_step)
		_validate_overlays(grid, highlight_cell, path_cells, normalized_step)

	_check(grid.redraw_count == 6, "six rotations redraw six times")
	_check(emitted_steps.size() == 6, "six rotations emit six times")
	_check(grid.projection_rotation_steps == 0, "six rotations return to step zero")
	for cell in grid.get_all_hexes():
		_check(grid.hex_to_world(cell).is_equal_approx(original_positions[cell]), "world position restored for %s" % cell)

	grid.rotate_projection(-1)
	_check(grid.projection_rotation_steps == 5, "negative rotation wraps to step five")
	_validate_round_trip(grid, 5)
	grid.rotate_projection(1)
	_check(grid.projection_rotation_steps == 0, "inverse rotation returns to zero")

	var camera := CameraControllerScript.new()
	camera.name = "ProjectionCamera"
	camera.grid_path = NodePath("../ProjectionGrid")
	camera.projection_rotation_enabled = true
	camera.edge_scroll_enabled = false
	camera.pan_limit_padding = Vector2(2000.0, 2000.0)
	root.add_child(camera)
	var anchor_cell := Vector2i(0, 1)
	var anchor_offset := Vector2(3.25, -2.5)
	camera.global_position = grid.to_global(grid.cell_to_world(anchor_cell) + anchor_offset)
	var fixed_camera_position := camera.global_position
	var fixed_camera_limits := Vector4i(camera.limit_left, camera.limit_top, camera.limit_right, camera.limit_bottom)
	camera._rotate_grid_projection(1)
	_check(is_zero_approx(camera.rotation), "camera canvas remains unrotated")
	_check(camera.ignore_rotation, "camera ignores canvas rotation")
	_check(grid.projection_rotation_steps == 1, "camera rotates grid projection")
	_check(camera.global_position.is_equal_approx(fixed_camera_position), "camera stays fixed while projection direction changes")
	_check(Vector4i(camera.limit_left, camera.limit_top, camera.limit_right, camera.limit_bottom) == fixed_camera_limits, "camera limits stay fixed while projection direction changes")
	grid.rotate_projection(-1)

	# Exercise the animated lifecycle directly even under the headless display,
	# where normal camera input intentionally takes the immediate test path.
	camera.projection_rotation_duration = 0.02
	camera._begin_projection_rotation_animation(1)
	_check(camera._is_projection_rotation_blocked(), "animation locks repeated projection input")
	_check(grid.projection_rotation_in_progress, "animation exposes its input lock on the grid")
	grid.rotate_projection(1)
	camera._start_projection_rotation_tween()
	await create_timer(0.20).timeout
	_check(not camera._is_projection_rotation_blocked(), "animation releases projection input")
	_check(not grid.projection_rotation_in_progress, "animation clears the grid input lock")
	grid.rotate_projection(-1)

	_check(GridDepthScript.current_hex_projection_steps == 0, "global projection state restored")
	camera.free()
	unit.free()
	grid.free()

	if _failures.is_empty():
		print("[ValidateHexProjectionRotation] PASS")
		quit(0)
	else:
		for failure in _failures:
			push_error("[ValidateHexProjectionRotation] %s" % failure)
		quit(1)

func _validate_round_trip(grid: TestHexGrid, step: int, validate_all_picks: bool = false) -> void:
	var occupied_positions: Dictionary = {}
	for cell in grid.get_all_hexes():
		var world := grid.hex_to_world(cell)
		# Elevated top polygons can visibly cover a lower neighbour's center. In
		# that overlap, picking the frontmost polygon is intentional; the elevated
		# cell itself must still always round-trip.
		if validate_all_picks or grid.get_hex_height(cell) > 0:
			_check(grid.world_to_hex(world) == cell, "world-to-hex round trip for %s at step %d" % [cell, step])
		var position_key := "%0.4f,%0.4f" % [world.x, world.y]
		_check(not occupied_positions.has(position_key), "unique projected position for %s at step %d" % [cell, step])
		occupied_positions[position_key] = true
		_check(GridDepthScript.hex_tile(cell, grid.get_hex_height(cell), grid.hex_size) == grid._z_tile(cell, grid.get_hex_height(cell)), "depth matches grid for %s at step %d" % [cell, step])

func _validate_polygon_picking(grid: TestHexGrid) -> void:
	var cell := Vector2i.ZERO
	var point_inside_visual_hex := grid.hex_to_world(cell) + Vector2(grid.hex_size * 0.95, 0.0)
	_check(Geometry2D.is_point_in_polygon(point_inside_visual_hex, grid.get_hex_polygon(cell)), "picking test point is inside the visual hex")
	_check(grid.world_to_hex(point_inside_visual_hex) == cell, "picking follows polygon boundary rather than nearest center")

func _validate_overlays(grid: TestHexGrid, highlight_cell: Vector2i, path_cells: Array, step: int) -> void:
	_check(not grid._highlight_polys.is_empty(), "highlight exists at step %d" % step)
	if not grid._highlight_polys.is_empty():
		_check(_points_match(grid._highlight_polys[0].polygon, grid.get_hex_polygon(highlight_cell)), "highlight reprojection at step %d" % step)
	_check(not grid._cursor_polys.is_empty(), "cursor exists at step %d" % step)
	if not grid._cursor_polys.is_empty():
		_check(_points_match(grid._cursor_polys[0].points, grid.get_hex_polygon(highlight_cell)), "cursor reprojection at step %d" % step)
	_check(grid._move_path_line != null, "path exists at step %d" % step)
	if grid._move_path_line != null:
		var expected_points := PackedVector2Array()
		for cell in path_cells:
			expected_points.append(grid.hex_to_world(cell))
		_check(_points_match(grid._move_path_line.points, expected_points), "path reprojection at step %d" % step)

func _points_match(actual: PackedVector2Array, expected: PackedVector2Array) -> bool:
	if actual.size() != expected.size():
		return false
	for index in range(actual.size()):
		if not actual[index].is_equal_approx(expected[index]):
			return false
	return true

func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures.append(label)
