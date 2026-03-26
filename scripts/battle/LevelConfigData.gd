class_name LevelConfigData
extends Resource

const LevelTileData = preload("res://scripts/battle/LevelTileData.gd")
const LevelRegionData = preload("res://scripts/battle/LevelRegionData.gd")
const LevelSpawnData = preload("res://scripts/battle/LevelSpawnData.gd")

@export var map_size: Vector2i = Vector2i(10, 10)
@export var regions: Array[Resource] = []
@export var tiles: Array[LevelTileData] = []
@export var player_spawns: Array[LevelSpawnData] = []
@export var enemy_spawns: Array[LevelSpawnData] = []
