extends SceneTree

const Grid = preload("res://scripts/battle/HexGrid.gd")
const UnitLoader = preload("res://scripts/units/UnitDataCsvLoader.gd")
const VisualLoader = preload("res://scripts/units/UnitVisualDataLoader.gd")
const UnitScene = preload("res://scenes/units/BattleUnit.tscn")

const BATCH_ONE := ["enemy_goblin_minion", "enemy_warrior", "enemy_goblin_shieldbearer", "enemy_trap_thrower"]
const BATCH_TWO := ["enemy_boar", "enemy_archer_fast", "enemy_archer_scout", "enemy_goblin_raider"]
const UNIT_IDS := BATCH_ONE + BATCH_TWO
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	VisualLoader.reload()
	var units := UnitLoader.load_units("res://resources/units/unit_data.csv")
	for unit_id in UNIT_IDS:
		_check(units.has(unit_id), "missing unit data: %s" % unit_id)
		var visual = VisualLoader.find_visual(unit_id)
		_check(visual != null, "missing visual data: %s" % unit_id)
		if visual == null or not units.has(unit_id):
			continue
		_check(visual.has_battle_visual(), "missing battle texture: %s" % unit_id)
		if not visual.has_battle_visual():
			continue
		_check(visual.facing_mode == UnitVisualData.FacingMode.SIX_DIR, "wrong facing mode: %s" % unit_id)
		_check(visual.battle_texture.get_size() == Vector2(64, 384), "wrong sheet size: %s" % unit_id)
		_check(visual.battle_spritesheet_hframes == 1 and visual.battle_spritesheet_vframes == 6, "wrong frame grid: %s" % unit_id)
		_check(visual.battle_texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "wrong texture filter: %s" % unit_id)
		var image: Image = visual.battle_texture.get_image()
		for dir_index in range(6):
			var occupied := false
			for y in range(dir_index * 64, (dir_index + 1) * 64):
				for x in range(64):
					if image.get_pixel(x, y).a > 0.5:
						occupied = true
						break
				if occupied:
					break
			_check(occupied, "empty direction %d: %s" % [dir_index, unit_id])
		var unit = UnitScene.instantiate()
		unit.data = units[unit_id]
		unit.hex_mode = true
		root.add_child(unit)
		await process_frame
		_check(unit.get_node_or_null("BodyMain") == null, "capsule fallback active: %s" % unit_id)
		for dir_index in range(Grid.DIRS.size()):
			unit.set_facing_dir(Grid.DIRS[dir_index])
			var sprite := unit.get_node("Sprite2D") as Sprite2D
			_check(sprite.region_enabled and not sprite.flip_h, "wrong sprite mode at direction %d: %s" % [dir_index, unit_id])
			_check(is_equal_approx(sprite.region_rect.position.y, dir_index * 64.0), "wrong direction row %d: %s" % [dir_index, unit_id])
		for rotation in range(6):
			unit.refresh_hex_projection(rotation)
			for dir_index in range(6):
				unit.set_facing_dir(Grid.rotate_axial(Grid.DIRS[dir_index], -rotation))
				var sprite := unit.get_node("Sprite2D") as Sprite2D
				_check(is_equal_approx(sprite.region_rect.position.y, dir_index * 64.0), "wrong rotated direction %d at camera %d: %s" % [dir_index, rotation, unit_id])
		unit.queue_free()
		await process_frame
	if "--save-preview" in OS.get_cmdline_user_args():
		await _save_preview(units)
	print("Enemy unit visual validation: %d failures" % failures)
	quit(1 if failures else 0)


func _save_preview(units: Dictionary) -> void:
	var preview_ids: Array = BATCH_TWO if "--batch-02" in OS.get_cmdline_user_args() else BATCH_ONE
	var preview_path := "res://docs/art/enemy-battle-art-batch-02-preview.png" if "--batch-02" in OS.get_cmdline_user_args() else "res://docs/art/enemy-battle-art-batch-01-preview-v2.png"
	root.content_scale_size = Vector2i.ZERO
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1000, 900)
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.15, 0.18, 0.17)
	backdrop.size = Vector2(1000, 900)
	root.add_child(backdrop)
	var directions := ["SE", "S", "SW", "NW", "N", "NE"]
	for column in preview_ids.size():
		var heading := Label.new()
		heading.text = String(preview_ids[column]).trim_prefix("enemy_")
		heading.position = Vector2(100 + column * 220, 20)
		root.add_child(heading)
	for row in directions.size():
		var caption := Label.new()
		caption.text = directions[row]
		caption.position = Vector2(25, 105 + row * 130)
		root.add_child(caption)
		for column in preview_ids.size():
			var unit = UnitScene.instantiate()
			unit.data = units[preview_ids[column]]
			unit.hex_mode = true
			unit.position = Vector2(170 + column * 220, 155 + row * 130)
			var anchor := Polygon2D.new()
			anchor.polygon = PackedVector2Array([Vector2(-7, 0), Vector2(0, -3), Vector2(7, 0), Vector2(0, 3)])
			anchor.color = Color(0.8, 0.65, 0.35, 0.8)
			anchor.position = unit.position
			root.add_child(anchor)
			unit.scale = Vector2.ONE * 2.3
			root.add_child(unit)
			unit.set_facing_dir(Grid.DIRS[row])
			unit.get_node("HealthBar").hide()
			unit.get_node("FacingIndicator").hide()
	await process_frame
	await RenderingServer.frame_post_draw
	var capture := root.get_texture().get_image()
	_check(capture.save_png(preview_path) == OK, "failed to save preview")


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error(message)
