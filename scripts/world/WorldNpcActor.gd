class_name WorldNpcActor
extends Node2D

const GridDepthScript = preload("res://scripts/battle/GridDepth.gd")

var grid_pos: Vector2i = Vector2i.ZERO
var elevation_level: int = 0
var npc_id: String = ""
var interaction_body_radius: float = 11.5

var _name_label: Label = null

func _ready() -> void:
	if _name_label != null:
		_sync_depth()

func configure(npc_data: Dictionary) -> void:
	npc_id = String(npc_data.get("id", "npc"))
	for n in ["BodyOutline", "BodyMain", "BodyShine", "NPCName"]:
		var old := get_node_or_null(n)
		if old != null:
			old.queue_free()

	var team := int(npc_data.get("visual_team", 0))
	var team_color := Color(0.3, 0.55, 1.0) if team == 0 else Color(1.0, 0.45, 0.2)

	var outline := Polygon2D.new()
	outline.name = "BodyOutline"
	outline.polygon = _make_capsule_points(7.8, -7.8, -29.2, 10)
	outline.color = team_color.darkened(0.45)
	add_child(outline)
	move_child(outline, 0)

	var body := Polygon2D.new()
	body.name = "BodyMain"
	body.polygon = _make_capsule_points(7.0, -7.0, -28.0, 10)
	body.color = team_color
	add_child(body)
	move_child(body, 1)

	var shine := Polygon2D.new()
	shine.name = "BodyShine"
	shine.polygon = _make_capsule_points(3.0, -19.0, -30.0, 8)
	shine.position = Vector2(-2.5, 0.0)
	shine.color = team_color.lightened(0.45)
	shine.modulate.a = 0.55
	add_child(shine)
	move_child(shine, 2)

	_name_label = Label.new()
	_name_label.name = "NPCName"
	_name_label.position = Vector2(-42, -48)
	_name_label.custom_minimum_size = Vector2(84, 14)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.add_theme_font_size_override("font_size", 10)
	_name_label.text = String(npc_data.get("title", "NPC"))
	_name_label.modulate = Color(0.93, 0.95, 1.0, 0.95)
	add_child(_name_label)

	_sync_depth()

func _sync_depth() -> void:
	z_as_relative = false
	z_index = GridDepthScript.unit(grid_pos, elevation_level)

func _make_capsule_points(w: float, bot_y: float, top_y: float, steps: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(steps + 1):
		var a = PI + i * PI / steps
		pts.append(Vector2(cos(a) * w, top_y + sin(a) * w))
	for i in range(steps + 1):
		var a = i * PI / steps
		pts.append(Vector2(cos(a) * w, bot_y + sin(a) * w))
	return pts

func hit_test_world_point(world_pos: Vector2, padding: float = 0.0) -> bool:
	var local := to_local(world_pos)
	var r := interaction_body_radius + maxf(0.0, padding)
	var top_center := Vector2(0.0, -28.0)
	var bottom_center := Vector2(0.0, -7.0)
	if local.distance_to(top_center) <= r:
		return true
	if local.distance_to(bottom_center) <= r:
		return true
	if abs(local.x) <= r and local.y >= -28.0 and local.y <= -7.0:
		return true
	return false
