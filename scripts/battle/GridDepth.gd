class_name GridDepth
extends RefCounted

const HALF_SQRT3 := 0.8660254
const SQRT3 := 1.7320508
const ISO_SQUISH := 0.6

static var current_hex_size: float = 20.0
static var current_hex_projection_steps: int = 0

static func _rotate_hex_for_projection(hex: Vector2i) -> Vector2i:
	var result := hex
	for _i in range(posmod(current_hex_projection_steps, 6)):
		result = Vector2i(-result.y, result.x + result.y)
	return result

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
	return unit(cell, height) + 1

static func invalid_ramp_overlay(cell: Vector2i, height: int) -> int:
	return highlight(cell, height) + 5

static func spawn_marker(cell: Vector2i) -> int:
	return (cell.x + cell.y) * 4 + 24

static func object(cell: Vector2i, height: int) -> int:
	return (cell.x + cell.y) * 4 + height * 2

# ═══════════════════════════════════════════════════════════════
#  Hex grid Z-order (projected Y + height)
# ═══════════════════════════════════════════════════════════════

static func hex_tile(hex: Vector2i, height: int, hex_size: float) -> int:
	var projected_hex := _rotate_hex_for_projection(hex)
	var base_y = hex_size * (HALF_SQRT3 * projected_hex.x + SQRT3 * projected_hex.y) * ISO_SQUISH
	return roundi(base_y) + height * 14

static func hex_cursor(hex: Vector2i, height: int, hex_size: float) -> int:
	return hex_tile(hex, height, hex_size) + 1

static func hex_highlight(hex: Vector2i, height: int, hex_size: float) -> int:
	return hex_tile(hex, height, hex_size) + 5

static func hex_unit(hex: Vector2i, height: int, hex_size: float) -> int:
	return hex_tile(hex, height, hex_size) + 10

static func hex_obstacle(hex: Vector2i, height: int, hex_size: float) -> int:
	return hex_tile(hex, height, hex_size) + 10

static func hex_object(hex: Vector2i, height: int, hex_size: float) -> int:
	return hex_tile(hex, height, hex_size) + 3
