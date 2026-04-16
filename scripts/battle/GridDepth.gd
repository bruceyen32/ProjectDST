class_name GridDepth
extends RefCounted

static func tile(cell: Vector2i, height: int) -> int:
	return (cell.x + cell.y) * 4 - height * 2

static func cursor(cell: Vector2i, height: int) -> int:
	return tile(cell, height) + 1

static func highlight(cell: Vector2i, height: int) -> int:
	return tile(cell, height) + 1

static func unit(cell: Vector2i, height: int) -> int:
	return (cell.x + cell.y) * 4 + height * 2 + 1

static func height_face(cell: Vector2i) -> int:
	return (cell.x + cell.y) * 4 + 2

static func obstacle(cell: Vector2i, height: int) -> int:
	# Above the tile and height faces on the same cell, below units on the front-adjacent cell.
	return unit(cell, height) + 1

static func invalid_ramp_overlay(cell: Vector2i, height: int) -> int:
	return highlight(cell, height) + 5

static func spawn_marker(cell: Vector2i) -> int:
	return (cell.x + cell.y) * 4 + 24

static func object(cell: Vector2i, height: int) -> int:
	# Above tile/highlight, below units — props render behind characters.
	return (cell.x + cell.y) * 4 + height * 2