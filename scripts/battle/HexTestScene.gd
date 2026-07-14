extends Node2D

@onready var hex_grid: HexGrid = $HexGrid
@onready var _camera: Camera2D = $Camera2D
var _generator: HexMapGenerator

var _is_dragging: bool = false
var _drag_start_mouse: Vector2 = Vector2.ZERO
var _drag_start_camera: Vector2 = Vector2.ZERO

func _ready() -> void:
	_generator = HexMapGenerator.new()
	_generator.map_radius = hex_grid.map_radius
	_generator.max_elevation = 1
	_generator.hill_density = 1.5
	_regenerate_map()

func _regenerate_map() -> void:
	var data = _generator.generate()
	hex_grid.clear_map()

	var hexes = hex_grid.get_all_hexes()
	for hex in hexes:
		var h = int(data["height"].get(hex, 0))
		var t = String(data["terrain"].get(hex, "plains"))
		hex_grid.set_hex_height(hex, h)
		hex_grid.set_terrain_variant(hex, t)

	hex_grid.draw_base_map()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_SPACE:
		_regenerate_map()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
		_is_dragging = event.pressed
		if _is_dragging:
			_drag_start_mouse = get_viewport().get_mouse_position()
			_drag_start_camera = _camera.position
	elif event is InputEventMouseMotion and _is_dragging:
		var delta = get_viewport().get_mouse_position() - _drag_start_mouse
		_camera.position = _drag_start_camera - delta * _camera.zoom
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _is_dragging:
			return
		var hex = hex_grid.world_to_hex(get_global_mouse_position())
		if hex_grid.is_valid_hex(hex):
			var reachable = hex_grid.get_reachable_hexes(hex, 3)
			hex_grid.highlight_hexes(reachable, Color(0.2, 0.6, 1.0, 0.4))
			print("Clicked hex: ", hex, " height: ", hex_grid.get_hex_height(hex), " terrain: ", hex_grid.get_terrain_variant(hex))
