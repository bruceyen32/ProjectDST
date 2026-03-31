extends RefCounted
class_name NodeMapLoader

static func load_map(map_path: String) -> Dictionary:
	var result := {
		"ok": false,
		"map": {},
		"errors": PackedStringArray(),
		"warnings": PackedStringArray(),
	}

	var file := FileAccess.open(map_path, FileAccess.READ)
	if file == null:
		result["errors"].append("NodeMapLoader: failed to open map file: %s" % map_path)
		return result

	var text := file.get_as_text()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		result["errors"].append("NodeMapLoader: map root must be a JSON object: %s" % map_path)
		return result

	var src: Dictionary = parsed
	var map_id := String(src.get("map_id", "")).strip_edges()
	if map_id.is_empty():
		result["errors"].append("NodeMapLoader: missing map_id")

	var start_node := String(src.get("start_node", "")).strip_edges()
	if start_node.is_empty():
		result["errors"].append("NodeMapLoader: missing start_node")

	var default_move_cost: Dictionary = _normalize_cost(src.get("default_move_cost", {}), result["warnings"], "default_move_cost")
	if default_move_cost.is_empty():
		default_move_cost = {"supplies": 1, "time": 1}

	var src_nodes: Array = src.get("nodes", [])
	if src_nodes.is_empty():
		result["errors"].append("NodeMapLoader: nodes list is empty")

	var nodes_by_id: Dictionary = {}
	var node_order: Array[String] = []

	for i in range(src_nodes.size()):
		var raw: Variant = src_nodes[i]
		if typeof(raw) != TYPE_DICTIONARY:
			result["errors"].append("NodeMapLoader: nodes[%d] must be an object" % i)
			continue
		var node: Dictionary = raw
		var node_id := String(node.get("id", "")).strip_edges()
		if node_id.is_empty():
			result["errors"].append("NodeMapLoader: nodes[%d] missing id" % i)
			continue
		if nodes_by_id.has(node_id):
			result["errors"].append("NodeMapLoader: duplicate node id '%s'" % node_id)
			continue

		var normalized_node := {
			"id": node_id,
			"name": String(node.get("name", node_id)),
			"type": String(node.get("type", "wild")),
			"x": int(node.get("x", 0)),
			"y": int(node.get("y", 0)),
			"description": String(node.get("description", "")),
			"node_events": _normalize_events(node.get("node_events", []), result["warnings"], "node:%s" % node_id),
			"neighbors": [],
		}

		var src_neighbors: Array = node.get("neighbors", [])
		for n in src_neighbors:
			var edge := _normalize_edge(n, default_move_cost, result["warnings"], node_id)
			if not edge.is_empty():
				normalized_node["neighbors"].append(edge)

		nodes_by_id[node_id] = normalized_node
		node_order.append(node_id)

	if not start_node.is_empty() and not nodes_by_id.has(start_node):
		result["errors"].append("NodeMapLoader: start_node '%s' not found in nodes" % start_node)

	for node_id in node_order:
		var node: Dictionary = nodes_by_id[node_id]
		var neighbors: Array = node.get("neighbors", [])
		for edge in neighbors:
			var target := String(edge.get("to", ""))
			if target.is_empty() or not nodes_by_id.has(target):
				result["errors"].append("NodeMapLoader: node '%s' has invalid edge target '%s'" % [node_id, target])

	if not result["errors"].is_empty():
		return result

	result["ok"] = true
	result["map"] = {
		"map_id": map_id,
		"display_name": String(src.get("display_name", map_id)),
		"start_node": start_node,
		"default_move_cost": default_move_cost,
		"nodes_by_id": nodes_by_id,
		"node_order": node_order,
	}
	return result

static func _normalize_edge(raw_edge: Variant, default_move_cost: Dictionary, warnings: PackedStringArray, from_node: String) -> Dictionary:
	var edge := {
		"to": "",
		"cost": default_move_cost,
		"path_events": [],
	}

	if typeof(raw_edge) == TYPE_STRING:
		edge["to"] = String(raw_edge).strip_edges()
		return edge

	if typeof(raw_edge) != TYPE_DICTIONARY:
		warnings.append("NodeMapLoader: node '%s' has a non-object edge; skipped" % from_node)
		return {}

	var dict_edge: Dictionary = raw_edge
	edge["to"] = String(dict_edge.get("to", "")).strip_edges()
	if edge["to"].is_empty():
		warnings.append("NodeMapLoader: node '%s' has edge with empty 'to'; skipped" % from_node)
		return {}

	var custom_cost := _normalize_cost(dict_edge.get("cost", default_move_cost), warnings, "edge:%s->%s" % [from_node, edge["to"]])
	edge["cost"] = custom_cost if not custom_cost.is_empty() else default_move_cost
	edge["path_events"] = _normalize_events(dict_edge.get("path_events", []), warnings, "edge:%s->%s" % [from_node, edge["to"]])
	return edge

static func _normalize_cost(raw_cost: Variant, warnings: PackedStringArray, context: String) -> Dictionary:
	if typeof(raw_cost) != TYPE_DICTIONARY:
		warnings.append("NodeMapLoader: %s cost is not an object; using defaults" % context)
		return {}

	var cost_dict: Dictionary = raw_cost
	var supplies := maxi(0, int(cost_dict.get("supplies", 1)))
	var time_cost := maxi(0, int(cost_dict.get("time", 1)))
	return {
		"supplies": supplies,
		"time": time_cost,
	}

static func _normalize_events(raw_events: Variant, warnings: PackedStringArray, context: String) -> Array[Dictionary]:
	var normalized: Array[Dictionary] = []
	if typeof(raw_events) != TYPE_ARRAY:
		warnings.append("NodeMapLoader: %s events are not an array; ignored" % context)
		return normalized

	for i in range(raw_events.size()):
		var raw: Variant = raw_events[i]
		if typeof(raw) == TYPE_STRING:
			var event_id := String(raw).strip_edges()
			if event_id.is_empty():
				warnings.append("NodeMapLoader: %s event[%d] is empty string; skipped" % [context, i])
				continue
			normalized.append({
				"id": event_id,
				"event_id": event_id,
				"override_keys": PackedStringArray(["id", "event_id"]),
				"pool": "",
				"weight": 1.0,
				"trigger": "always",
				"chance": 1.0,
				"once_per_run": false,
				"max_triggers": -1,
				"conditions": {},
				"title": "",
				"description": "",
				"dialogue_id": "",
				"effects": {},
				"combat_scene": "",
				"combat_payload": {},
			})
			continue
		if typeof(raw) != TYPE_DICTIONARY:
			warnings.append("NodeMapLoader: %s event[%d] is not an object; skipped" % [context, i])
			continue
		var event: Dictionary = raw
		var override_keys := PackedStringArray()
		for key in event.keys():
			override_keys.append(String(key))
		normalized.append({
			"id": String(event.get("id", "%s_%d" % [context, i])),
			"event_id": String(event.get("event_id", "")),
			"override_keys": override_keys,
			"pool": String(event.get("pool", "")),
			"weight": float(event.get("weight", 1.0)),
			"trigger": String(event.get("trigger", "always")),
			"chance": float(event.get("chance", 1.0)),
			"once_per_run": bool(event.get("once_per_run", false)),
			"max_triggers": int(event.get("max_triggers", -1)),
			"conditions": event.get("conditions", {}),
			"title": String(event.get("title", "Unknown Event")),
			"description": String(event.get("description", "")),
			"dialogue_id": String(event.get("dialogue_id", "")),
			"effects": event.get("effects", {}),
			"combat_scene": String(event.get("combat_scene", "")),
			"combat_payload": event.get("combat_payload", {}),
		})
	return normalized
