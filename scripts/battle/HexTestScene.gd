extends Node2D

@onready var hex_grid: HexGrid = $HexGrid
var _generator: HexMapGenerator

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
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var hex = hex_grid.world_to_hex(get_global_mouse_position())
		if hex_grid.is_valid_hex(hex):
			var reachable = hex_grid.get_reachable_hexes(hex, 3)
			hex_grid.highlight_hexes(reachable, Color(0.2, 0.6, 1.0, 0.4))
			print("Clicked hex: ", hex, " height: ", hex_grid.get_hex_height(hex), " terrain: ", hex_grid.get_terrain_variant(hex))
