extends SceneTree

const Grid = preload("res://scripts/battle/HexGrid.gd")
const SurfaceVisualLoader = preload("res://scripts/battle/SurfaceVisualDataLoader.gd")

var failures := 0
var save_preview := false
var preview_path := "res://docs/design/surface_visuals_v1_preview.png"


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument == "--save-preview":
			save_preview = true
		elif argument.begins_with("--preview-path="):
			preview_path = argument.trim_prefix("--preview-path=")

	root.size = Vector2i(1600, 900)
	var grid := Grid.new()
	grid.map_radius = 7
	grid.hex_size = 20.0
	grid.show_background = false
	grid.show_forest_boundary_tiles = true
	grid.forest_boundary_rings = 3
	grid.forest_intrusion_enabled = false
	for node_name in ["TileContainer", "HighlightLayer"]:
		var node := Node2D.new()
		node.name = node_name
		grid.add_child(node)
	root.add_child(grid)
	grid.position = Vector2(800.0, 465.0)
	grid.scale = Vector2.ONE * 2.25

	var patches := {
		"water": Vector2i(-3, 0),
		"ice": Vector2i(3, 0),
		"oil": Vector2i(0, -3),
		"fire": Vector2i(0, 3),
	}
	var painted_cells: Dictionary = {}
	for surface_id in patches:
		_check(SurfaceVisualLoader.find_visual(surface_id) != null, "missing visual catalog entry for %s" % surface_id)
		for cell in grid.get_all_hexes():
			if Grid.hex_distance(cell, patches[surface_id]) <= 2:
				grid.set_cell_surface(cell, surface_id)
				painted_cells[cell] = surface_id
	var expected_surface_cells := painted_cells.size()

	grid.draw_base_map()
	await process_frame

	var overlay_count := 0
	var fire_effects: Array[Sprite2D] = []
	var edge_count := 0
	for child in grid.tile_container.get_children():
		var role := String(child.get_meta("surface_visual_role", ""))
		if child is Polygon2D and role == "overlay":
			overlay_count += 1
		elif child is Line2D and role == "outer_edge":
			edge_count += 1
		elif child is Sprite2D and role == "loop_effect" and String(child.get_meta("surface_visual_id", "")) == "fire":
			fire_effects.append(child)
	_check(overlay_count == expected_surface_cells, "surface overlay count does not match painted cells")
	_check(edge_count > 0 and edge_count < expected_surface_cells * 6, "surface outer edges did not merge connected cells")
	_check(fire_effects.size() >= 5 and fire_effects.size() <= 14, "fire loop density is outside the intended sparse range")

	var frame_before := fire_effects[0].frame if not fire_effects.is_empty() else -1
	await create_timer(0.18).timeout
	var frame_after := fire_effects[0].frame if not fire_effects.is_empty() else -1
	_check(frame_before != frame_after, "fire loop animation did not advance")

	if save_preview:
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		_check(image.save_png(preview_path) == OK, "failed to save surface preview")

	print("Surface visual validation: %d failures, %d overlays, %d outer edges, %d fire loops" % [failures, overlay_count, edge_count, fire_effects.size()])
	quit(1 if failures else 0)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error(message)
