## LevelObjectData.gd — Prop / decorative object placed on a map tile.
## Objects are visual overlays (trees, rocks, buildings) that sit above the
## tile surface.  They do not block movement by default and are editor-only
## configuration data; runtime gameplay systems may choose to interpret them.

class_name LevelObjectData
extends Resource

const PropVisualDataLoader = preload("res://scripts/battle/PropVisualDataLoader.gd")

enum ObjectType {
	TREE     = 0,
	ROCK     = 1,
	BUILDING = 2,
}

const OBJECT_TYPE_NAMES: Array[String] = ["tree", "rock", "building"]

## Isometric grid cell this object occupies.
@export var cell: Vector2i = Vector2i.ZERO

## Object category: 0 = tree, 1 = rock, 2 = building.
@export_enum("tree", "rock", "building") var object_type: int = 0

## Sub-variant index — 對應 PropVisualData.variant / catalog。
@export var variant: int = 0
## 可選：直接指定 prop_id（優先於 object_type+variant 查表）
@export var prop_visual_id: String = ""


func get_prop_visual() -> PropVisualData:
	var pid := prop_visual_id.strip_edges()
	if pid != "":
		var by_id = PropVisualDataLoader.find_visual(pid)
		if by_id != null:
			return by_id
	return PropVisualDataLoader.find_for_object_type_enum(object_type, variant)
