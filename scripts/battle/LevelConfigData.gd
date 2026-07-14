class_name LevelConfigData
extends Resource

const LevelTileData = preload("res://scripts/battle/LevelTileData.gd")
const LevelRegionData = preload("res://scripts/battle/LevelRegionData.gd")
const LevelSpawnData = preload("res://scripts/battle/LevelSpawnData.gd")
const LevelObjectData = preload("res://scripts/battle/LevelObjectData.gd")

@export var map_size: Vector2i = Vector2i(10, 10)
## For hex grid: map radius (axial). 0 means derive from map_size.
@export var map_radius: int = 0
## Default height for cells not explicitly listed in tiles.
@export var base_height: int = 0
@export var regions: Array[Resource] = []
@export var tiles: Array[LevelTileData] = []
@export var player_spawns: Array[LevelSpawnData] = []
@export var enemy_spawns: Array[LevelSpawnData] = []
## Prop objects placed on the map (trees, rocks, buildings).
@export var objects: Array[LevelObjectData] = []
