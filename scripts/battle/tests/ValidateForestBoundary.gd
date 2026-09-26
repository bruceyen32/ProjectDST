extends SceneTree

const Grid = preload("res://scripts/battle/HexGrid.gd")

var failures := 0
var preview_path := "res://docs/design/forest_boundary_runtime_preview.png"
var save_preview := false

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--save-preview":
			save_preview = true
		if arg.begins_with("--preview-path="):
			preview_path = arg.trim_prefix("--preview-path=")

	root.size = Vector2i(1600, 900)
	var grid := Grid.new()
	grid.map_radius = 8
	grid.hex_size = 20.0
	grid.elevation_step = 14
	grid.forest_boundary_rings = 4
	grid.show_background = false
	for node_name in ["TileContainer", "HighlightLayer"]:
		var node := Node2D.new()
		node.name = node_name
		grid.add_child(node)
	root.add_child(grid)
	grid.position = Vector2(800.0, 475.0)
	grid.scale = Vector2.ONE * 2.1
	grid.set_hex_height(Vector2i(-2, -3), 2)
	grid.set_hex_height(Vector2i(-1, -3), 1)
	var reserved_spawn := Vector2i(grid.map_radius, 0)
	grid.configure_forest_intrusions([reserved_spawn])
	grid.draw_base_map()
	await process_frame

	var expected_playable := 1 + 3 * grid.map_radius * (grid.map_radius + 1)
	var outer_radius := grid.map_radius + grid.forest_boundary_rings
	var expected_boundary := 1 + 3 * outer_radius * (outer_radius + 1) - expected_playable
	_check(grid.get_all_hexes().size() == expected_playable, "playable cell count changed")
	_check(grid.get_forest_boundary_hexes().size() == expected_boundary, "boundary cell count mismatch")
	var rendered_ground := _count_boundary_ground(grid.tile_container)
	var rendered_trees := _variant_map(grid.tile_container).size()
	var expected_trees := 0
	for cell in grid.get_forest_boundary_hexes():
		if grid.has_forest_boundary_tree(cell):
			expected_trees += 1
	for cell in grid.forest_intrusion_cells:
		if grid.has_forest_boundary_tree(cell):
			expected_trees += 1
	_check(rendered_ground == expected_boundary, "not every boundary cell rendered ground")
	_check(rendered_trees == expected_trees, "tree rendering does not match deterministic distribution")
	var rendered_density := float(_count_outer_boundary_trees(grid)) / float(expected_boundary)
	_check(rendered_density >= 0.27 and rendered_density <= 0.33, "tree density is outside the 27-33 percent target")
	_check(_tree_cells_are_separated(grid), "adjacent forest boundary cells both contain trees")
	var intrusion_count := grid.forest_intrusion_cells.size()
	_check(intrusion_count >= 15 and intrusion_count <= 38, "forest intrusion count is outside the intended organic range")
	_check(_count_intrusion_ground(grid.tile_container) == intrusion_count, "not every intrusion cell rendered as forest ground")
	var deepest_intrusion := 0
	for cell in grid.forest_intrusion_cells:
		var intrusion_depth: int = grid.map_radius - Grid.hex_distance(Vector2i.ZERO, cell) + 1
		deepest_intrusion = maxi(deepest_intrusion, intrusion_depth)
		_check(intrusion_depth >= 1 and intrusion_depth <= grid.forest_intrusion_max_depth, "intrusion exceeded its configured depth")
		if intrusion_depth > 1:
			_check(grid._has_outward_forest_intrusion_neighbor(cell), "deep intrusion is disconnected from the outer forest")
		_check(not grid.is_walkable(cell), "forest intrusion cell became walkable")
		_check(grid.find_path(Vector2i.ZERO, cell).is_empty(), "pathfinder can enter a forest intrusion cell")
	_check(deepest_intrusion == grid.forest_intrusion_max_depth, "configured maximum intrusion depth was not exercised")
	_check(not grid.is_forest_intrusion_cell(reserved_spawn), "reserved spawn cell was replaced by forest")
	for neighbor in grid.get_neighbors(reserved_spawn):
		_check(not grid.is_forest_intrusion_cell(neighbor), "spawn clearance was not preserved")
	var ordinary_hover_cell := Vector2i.ZERO
	grid._on_cell_hovered(ordinary_hover_cell)
	_check(grid._cursor_polys.size() == 1, "ordinary playable cell did not show a cursor frame")
	var intrusion_hover_cell: Vector2i = grid.forest_intrusion_cells.keys()[0]
	grid._on_cell_hovered(intrusion_hover_cell)
	_check(grid._cursor_polys.is_empty(), "forest intrusion cell showed a cursor frame")

	var sample: Vector2i = grid.get_forest_boundary_hexes()[0]
	_check(not grid.is_valid_hex(sample), "decorative cell entered playable validity")
	_check(not grid.is_walkable(sample), "decorative cell became walkable")
	var variants_before := _variant_map(grid.tile_container)
	var intrusions_before := grid.forest_intrusion_cells.duplicate()
	grid.rotate_projection(1)
	await process_frame
	var variants_after := _variant_map(grid.tile_container)
	_check(variants_before == variants_after, "tree variants changed after projection rotation")
	_check(intrusions_before == grid.forest_intrusion_cells, "forest intrusions changed after projection rotation")

	if save_preview:
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var save_error := image.save_png(preview_path)
		_check(save_error == OK, "failed to save forest boundary preview")
	print("Forest boundary validation: %d failures, %d decorative cells, %d intrusions (depth %d), %d trees (%.1f%% outer density)" % [failures, expected_boundary, intrusion_count, deepest_intrusion, rendered_trees, rendered_density * 100.0])
	quit(1 if failures else 0)

func _count_boundary_ground(parent: Node) -> int:
	var count := 0
	for child in parent.get_children():
		if child is Polygon2D and child.has_meta("forest_boundary_cell"):
			count += 1
	return count

func _count_intrusion_ground(parent: Node) -> int:
	var count := 0
	for child in parent.get_children():
		if child is Polygon2D and child.has_meta("forest_intrusion_cell"):
			count += 1
	return count

func _count_outer_boundary_trees(grid) -> int:
	var count := 0
	for cell in grid.get_forest_boundary_hexes():
		if grid.has_forest_boundary_tree(cell):
			count += 1
	return count

func _variant_map(parent: Node) -> Dictionary:
	var result := {}
	for child in parent.get_children():
		if not child.has_meta("forest_variant"):
			continue
		result[child.get_meta("forest_boundary_cell")] = child.get_meta("forest_variant")
	return result

func _tree_cells_are_separated(grid) -> bool:
	var tree_cells := {}
	for cell in grid.get_forest_boundary_hexes():
		if grid.has_forest_boundary_tree(cell):
			tree_cells[cell] = true
	for cell in grid.forest_intrusion_cells:
		if grid.has_forest_boundary_tree(cell):
			tree_cells[cell] = true
	for cell in tree_cells.keys():
		for direction in Grid.DIRS:
			if tree_cells.has(cell + direction):
				return false
	return true

func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error(message)
