class_name LevelTileData
extends Resource

enum TileType {
	NORMAL,
	OBSTACLE,
	RAMP,
}

@export var cell: Vector2i = Vector2i.ZERO
@export_enum("normal", "obstacle", "ramp") var tile_type: int = TileType.NORMAL
@export var height: int = 0
@export var surface_id: String = "none"
@export_enum("plains", "brush", "sand", "swamp", "deep_water", "chasm", "wall", "mountain") var terrain_variant: String = "plains"
@export var ramp_uphill_dir: Vector2i = Vector2i(1, 0)
