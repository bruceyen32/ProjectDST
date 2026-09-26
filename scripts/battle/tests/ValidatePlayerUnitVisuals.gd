extends SceneTree

const Grid = preload("res://scripts/battle/HexGrid.gd")
const UnitLoader = preload("res://scripts/units/UnitDataCsvLoader.gd")
const VisualLoader = preload("res://scripts/units/UnitVisualDataLoader.gd")
const UnitScene = preload("res://scenes/units/BattleUnit.tscn")

const UNIT_IDS := ["player_warrior", "player_mage", "player_rogue", "player_cleric"]
const PREVIEW_CELLS := [Vector2i(-2, 1), Vector2i(0, 0), Vector2i(2, -1), Vector2i(0, 2)]
const PREVIEW_DIRS := [Vector2i(0, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(0, -1)]

var failures := 0
var save_preview := false
var preview_path := "res://docs/design/player_unit_visuals_v1_preview.png"


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument == "--save-preview":
			save_preview = true
		elif argument.begins_with("--preview-path="):
			preview_path = argument.trim_prefix("--preview-path=")

	root.size = Vector2i(1600, 900)
	VisualLoader.reload()
	var unit_data := UnitLoader.load_units("res://resources/units/unit_data.csv")
	var grid := Grid.new()
	grid.map_radius = 6
	grid.hex_size = 20.0
	grid.show_background = false
	grid.show_forest_boundary_tiles = true
	grid.forest_boundary_rings = 3
	grid.forest_intrusion_enabled = false
	for node_name in ["TileContainer", "HighlightLayer"]:
		var layer := Node2D.new()
		layer.name = node_name
		grid.add_child(layer)
	root.add_child(grid)
	grid.position = Vector2(800.0, 455.0)
	grid.scale = Vector2.ONE * 2.35

	for cell in grid.get_all_hexes():
		var terrain := "plains"
		if cell.x <= -3:
			terrain = "brush"
		elif cell.x >= 3:
			terrain = "sand"
		elif cell.y >= 3:
			terrain = "swamp"
		grid.set_terrain_variant(cell, terrain)
	grid.draw_base_map()

	var units: Array = []
	for index in UNIT_IDS.size():
		var unit_id: String = UNIT_IDS[index]
		_check(unit_data.has(unit_id), "missing unit data: %s" % unit_id)
		var visual = VisualLoader.find_visual(unit_id)
		_check(visual != null, "missing visual data: %s" % unit_id)
		if visual == null:
			continue
		_check(visual.has_battle_visual(), "missing battle texture: %s" % unit_id)
		var expected_frame_size := 64
		_check(visual.battle_texture.get_width() == expected_frame_size, "unexpected sheet width: %s" % unit_id)
		_check(visual.battle_texture.get_height() == expected_frame_size * 6, "unexpected sheet height: %s" % unit_id)
		_check(visual.battle_spritesheet_hframes == 1 and visual.battle_spritesheet_vframes == 6, "invalid frame grid: %s" % unit_id)
		_check(visual.battle_texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "pixel unit is not using nearest filtering: %s" % unit_id)
		_check(visual.frame_offsets.size() == Grid.DIRS.size(), "missing six-direction foot-anchor offsets: %s" % unit_id)

		var unit = UnitScene.instantiate()
		unit.data = unit_data[unit_id]
		unit.hex_mode = true
		unit.grid_pos = PREVIEW_CELLS[index]
		unit.position = grid.hex_to_world(unit.grid_pos)
		grid.add_child(unit)
		units.append(unit)
		await process_frame
		_check(unit.get_node_or_null("BodyMain") == null, "capsule fallback still active: %s" % unit_id)
		for direction_index in Grid.DIRS.size():
			unit.set_facing_dir(Grid.DIRS[direction_index])
			var sprite := unit.get_node("Sprite2D") as Sprite2D
			var indicator := unit.get_node("FacingIndicator") as Polygon2D
			_check(sprite.region_enabled, "sprite region disabled: %s" % unit_id)
			_check(indicator.z_as_relative and indicator.z_index == unit.FACING_INDICATOR_Z_OFFSET, "facing indicator depth offset is missing: %s" % unit_id)
			_check(not sprite.flip_h, "six-direction sprite should not use runtime mirroring: %s" % unit_id)
			_check(is_equal_approx(sprite.region_rect.position.y, direction_index * float(expected_frame_size)), "wrong direction row %d: %s" % [direction_index, unit_id])
			_check(sprite.position.is_equal_approx(visual.sprite_offset + visual.get_frame_offset(direction_index)), "foot-anchor offset not applied for direction %d: %s" % [direction_index, unit_id])
			_validate_ground_projected_indicator(indicator, Grid.DIRS[direction_index], unit_id)
		# A world-space direction that projects upper-left must always select NW,
		# including all six Q/E camera orientations.
		for rotation_step in range(6):
			unit.refresh_hex_projection(rotation_step)
			unit.set_facing_dir(Grid.rotate_axial(Vector2i(-1, 0), -rotation_step))
			var nw_sprite := unit.get_node("Sprite2D") as Sprite2D
			_check(is_equal_approx(nw_sprite.region_rect.position.y, 3.0 * expected_frame_size), "upper-left movement selects wrong row at rotation %d: %s" % [rotation_step, unit_id])
			_check(nw_sprite.position.is_equal_approx(visual.sprite_offset + visual.get_frame_offset(3)), "NW anchor lost after camera rotation: %s" % unit_id)
		unit.refresh_hex_projection(0)
		unit.set_facing_dir(PREVIEW_DIRS[index])

	await process_frame
	if save_preview:
		for _frame in range(4):
			await process_frame
		var image := root.get_texture().get_image()
		if image == null:
			_check(false, "headless renderer cannot capture the player unit preview")
		else:
			_check(image.save_png(preview_path) == OK, "failed to save player unit preview")

	print("Player unit visual validation: %d failures" % failures)
	grid.queue_free()
	await process_frame
	await process_frame
	quit(1 if failures else 0)


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error(message)


func _validate_ground_projected_indicator(indicator: Polygon2D, direction: Vector2i, unit_id: String) -> void:
	_check(indicator != null, "missing facing indicator: %s" % unit_id)
	if indicator == null or indicator.polygon.size() != 3:
		return
	var points := indicator.polygon
	var tip_plane := Vector2(points[0].x, points[0].y / Grid.ISO_SQUISH)
	var left_plane := Vector2(points[1].x, points[1].y / Grid.ISO_SQUISH)
	var right_plane := Vector2(points[2].x, points[2].y / Grid.ISO_SQUISH)
	var base_center := (left_plane + right_plane) * 0.5
	var arrow_axis := (tip_plane - base_center).normalized()
	var base_axis := (right_plane - left_plane).normalized()
	var expected_axis := Grid._hex_facing_to_ground_plane(direction, 1.0).normalized()
	_check(arrow_axis.dot(expected_axis) > 0.999, "facing indicator points off-axis for %s: %s" % [unit_id, direction])
	_check(absf(arrow_axis.dot(base_axis)) < 0.001, "facing indicator base is not square to the ground direction for %s: %s" % [unit_id, direction])
	_check(is_equal_approx(left_plane.distance_to(base_center), right_plane.distance_to(base_center)), "facing indicator is asymmetric on the ground plane for %s: %s" % [unit_id, direction])
