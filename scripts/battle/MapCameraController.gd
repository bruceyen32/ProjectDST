## MapCameraController.gd -- Camera2D panning/edge-scroll controller for large maps.
## Supports keyboard pan, middle-mouse drag pan, zoom, grid projection rotation,
## and map-bounds clamping.

class_name MapCameraController
extends Camera2D

signal follow_cancelled_by_manual

@export var grid_path: NodePath
@export var pan_speed: float = 900.0
## Edge panning is disabled by default; use keyboard arrows or middle-mouse drag.
@export var edge_scroll_enabled: bool = false
@export var edge_margin: int = 18
@export var edge_scroll_speed: float = 700.0
@export var drag_pan_enabled: bool = true
@export var pan_limit_padding: Vector2 = Vector2(320.0, 320.0)
@export var bottom_ui_pan_padding: float = 160.0
@export_range(0.5, 2.0, 0.05) var min_zoom: float = 0.75
@export_range(1.0, 4.0, 0.05) var max_zoom: float = 2.50
@export_range(0.01, 0.5, 0.01) var zoom_step: float = 0.12
@export var projection_rotation_enabled: bool = false

var _grid = null
var _is_dragging: bool = false
var _follow_target: Node2D = null
var _follow_enabled: bool = false

func _ready() -> void:
	ignore_rotation = true
	make_current()
	_setup_grid_ref()
	refresh_limits()

func _setup_grid_ref() -> void:
	_grid = get_node_or_null(grid_path)

func set_grid_ref(g) -> void:
	_grid = g
	refresh_limits()

func _unhandled_input(event: InputEvent) -> void:
	if projection_rotation_enabled and event is InputEventKey and event.pressed and not event.echo:
		var key_event := event as InputEventKey
		var key := key_event.physical_keycode if key_event.physical_keycode != 0 else key_event.keycode
		if key == KEY_Q:
			_rotate_grid_projection(-1)
			get_viewport().set_input_as_handled()
			return
		if key == KEY_E:
			_rotate_grid_projection(1)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_zoom_level(zoom.x * (1.0 + zoom_step))
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_zoom_level(zoom.x / (1.0 + zoom_step))
			get_viewport().set_input_as_handled()
			return
	if not drag_pan_enabled:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
		_is_dragging = event.pressed
	if event is InputEventMouseMotion and _is_dragging:
		_cancel_follow_by_manual()
		position -= event.relative / zoom.x
		_clamp_position_to_limits()

func _process(delta: float) -> void:
	if _follow_enabled and is_instance_valid(_follow_target):
		position = _follow_target.global_position

	var pan = Vector2.ZERO
	if Input.is_action_pressed("ui_left"):
		pan.x -= 1.0
	if Input.is_action_pressed("ui_right"):
		pan.x += 1.0
	if Input.is_action_pressed("ui_up"):
		pan.y -= 1.0
	if Input.is_action_pressed("ui_down"):
		pan.y += 1.0
	if pan != Vector2.ZERO:
		_cancel_follow_by_manual()
		position += pan.normalized() * pan_speed * delta
		_clamp_position_to_limits()

	if edge_scroll_enabled:
		_apply_edge_scroll(delta)

func refresh_limits() -> void:
	if _grid == null:
		_grid = get_node_or_null(grid_path)
	if _grid == null:
		return

	# Duck-typing: detect hex grid by map_radius, IsoGrid by map_width
	if "map_radius" in _grid and _grid.map_radius > 0:
		_refresh_limits_hex()
	else:
		_refresh_limits_iso()

func _refresh_limits_iso() -> void:
	if _grid.map_width <= 0 or _grid.map_height <= 0:
		return

	var corners = [
		_grid.to_global(_grid.cell_to_world(Vector2i(0, 0))),
		_grid.to_global(_grid.cell_to_world(Vector2i(_grid.map_width - 1, 0))),
		_grid.to_global(_grid.cell_to_world(Vector2i(0, _grid.map_height - 1))),
		_grid.to_global(_grid.cell_to_world(Vector2i(_grid.map_width - 1, _grid.map_height - 1))),
	]

	var min_x = corners[0].x
	var max_x = corners[0].x
	var min_y = corners[0].y
	var max_y = corners[0].y
	for p in corners:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)

	var pad_x = float(_grid.tile_width) if "tile_width" in _grid else 64.0
	var pad_y = float(_grid.tile_height) if "tile_height" in _grid else 64.0
	limit_left = int(min_x - pad_x - pan_limit_padding.x)
	limit_right = int(max_x + pad_x + pan_limit_padding.x)
	limit_top = int(min_y - pad_y - pan_limit_padding.y)
	limit_bottom = int(max_y + pad_y + pan_limit_padding.y + bottom_ui_pan_padding)

func _refresh_limits_hex() -> void:
	var hexes = _grid.get_all_hexes()
	if hexes.is_empty():
		return

	var min_x := INF
	var max_x := -INF
	var min_y := INF
	var max_y := -INF
	for hex in hexes:
		var world = _grid.to_global(_grid.cell_to_world(hex))
		min_x = minf(min_x, world.x)
		max_x = maxf(max_x, world.x)
		min_y = minf(min_y, world.y)
		max_y = maxf(max_y, world.y)

	var hs = _grid.hex_size if "hex_size" in _grid else 20.0
	var pad = hs * 3.0
	limit_left = int(min_x - pad - pan_limit_padding.x)
	limit_right = int(max_x + pad + pan_limit_padding.x)
	limit_top = int(min_y - pad - pan_limit_padding.y)
	limit_bottom = int(max_y + pad + pan_limit_padding.y + bottom_ui_pan_padding)

func _apply_edge_scroll(delta: float) -> void:
	var viewport_rect = get_viewport_rect()
	var mouse = get_viewport().get_mouse_position()
	var pan = Vector2.ZERO
	if mouse.x <= edge_margin:
		pan.x -= 1.0
	elif mouse.x >= viewport_rect.size.x - edge_margin:
		pan.x += 1.0
	if mouse.y <= edge_margin:
		pan.y -= 1.0
	elif mouse.y >= viewport_rect.size.y - edge_margin:
		pan.y += 1.0
	if pan != Vector2.ZERO:
		_cancel_follow_by_manual()
		position += pan.normalized() * edge_scroll_speed * delta
		_clamp_position_to_limits()

func focus_on_unit(unit, smooth_time: float = 0.0) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	var target_pos = unit.global_position
	if smooth_time > 0.0:
		var tween = create_tween()
		tween.tween_property(self, "position", target_pos, smooth_time).set_ease(Tween.EASE_OUT)
	else:
		position = target_pos

func start_follow_unit(unit, snap_to_target: bool = true) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	_follow_target = unit
	_follow_enabled = true
	if snap_to_target:
		position = unit.global_position

func stop_follow() -> void:
	_follow_target = null
	_follow_enabled = false

func _cancel_follow_by_manual() -> void:
	if not _follow_enabled:
		return
	stop_follow()
	follow_cancelled_by_manual.emit()

func _clamp_position_to_limits() -> void:
	var vp_half := get_viewport_rect().size * 0.5 / zoom
	var min_x := float(limit_left) + vp_half.x
	var max_x := float(limit_right) - vp_half.x
	var min_y := float(limit_top) + vp_half.y
	var max_y := float(limit_bottom) - vp_half.y
	position.x = (min_x + max_x) * 0.5 if min_x > max_x else clampf(position.x, min_x, max_x)
	position.y = (min_y + max_y) * 0.5 if min_y > max_y else clampf(position.y, min_y, max_y)

func _set_zoom_level(next_zoom: float) -> void:
	var clamped_zoom := clampf(next_zoom, min_zoom, max_zoom)
	if is_equal_approx(zoom.x, clamped_zoom):
		return
	_cancel_follow_by_manual()
	zoom = Vector2.ONE * clamped_zoom
	_clamp_position_to_limits()

func _rotate_grid_projection(direction: int) -> void:
	if not projection_rotation_enabled or direction == 0 or _grid == null:
		return
	if not _grid.has_method("rotate_projection"):
		return
	if _is_projection_rotation_blocked():
		return
	_cancel_follow_by_manual()
	var fixed_camera_position := global_position
	_grid.rotate_projection(signi(direction))
	# Projection rotates around the hex map's axial origin. Keep the camera
	# position and limits stationary so the battlefield stays anchored on screen
	# instead of following whichever logical cell was under the view center.
	global_position = fixed_camera_position
	if _grid.has_method("refresh_hover_projection"):
		_grid.refresh_hover_projection(_grid.to_local(get_global_mouse_position()))

func _is_projection_rotation_blocked() -> bool:
	var manager = get_node_or_null("../BattleManager")
	if manager == null or not "state" in manager:
		return false
	return manager.state == manager.BattleState.ANIMATING
