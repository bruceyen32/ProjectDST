## LevelObjectData.gd — Prop / decorative object placed on a map tile.
## Objects are visual overlays (trees, rocks, buildings) that sit above the
## tile surface.  They do not block movement by default and are editor-only
## configuration data; runtime gameplay systems may choose to interpret them.

class_name LevelObjectData
extends Resource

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

## Sub-variant index — reserved for future texture/mesh variants.
@export var variant: int = 0
