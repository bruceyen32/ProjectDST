extends SceneTree

var _failures: Array[String] = []
var _decision_node_count := 0
var _branching_node_count := 0
var _floor_width_counts := {2: 0, 3: 0, 4: 0, 5: 0}

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var run = get_root().get_node_or_null("RogueliteRun")
	if run == null:
		_failures.append("RogueliteRun autoload is required")
		_finish()
		return
	for iteration in range(500):
		run.start_new_run()
		_check_graph(run._run_state.get("run_nodes", []), iteration + 1)
	_finish()

func _check_graph(raw_nodes: Array, iteration: int) -> void:
	var nodes_by_id: Dictionary = {}
	for raw_node in raw_nodes:
		if typeof(raw_node) != TYPE_DICTIONARY:
			_failures.append("run %d contains a non-node value" % iteration)
			continue
		var node: Dictionary = raw_node
		var node_id := String(node.get("id", "")).strip_edges()
		if node_id == "" or nodes_by_id.has(node_id):
			_failures.append("run %d contains an invalid or duplicate node id" % iteration)
			continue
		nodes_by_id[node_id] = node
	if not nodes_by_id.has("entry"):
		_failures.append("run %d has no entry node" % iteration)
		return

	var reachable: Dictionary = {}
	var last_floor := 0
	for node_id in nodes_by_id.keys():
		last_floor = maxi(last_floor, int((nodes_by_id[node_id] as Dictionary).get("floor", 0)))
	var pending: Array[String] = ["entry"]
	while not pending.is_empty():
		var node_id: String = pending.pop_front()
		if reachable.has(node_id) or not nodes_by_id.has(node_id):
			continue
		reachable[node_id] = true
		var node: Dictionary = nodes_by_id[node_id]
		for raw_next in node.get("next", []):
			var next_id := String(raw_next)
			if not nodes_by_id.has(next_id):
				_failures.append("run %d references a missing child" % iteration)
				continue
			var child: Dictionary = nodes_by_id[next_id]
			if not (child.get("prev", []) as Array).has(node_id):
				_failures.append("run %d has mismatched forward and backward links" % iteration)
			pending.append(next_id)

	for node_id in nodes_by_id.keys():
		var node: Dictionary = nodes_by_id[node_id]
		if not reachable.has(node_id):
			_failures.append("run %d has an unreachable tower node" % iteration)
			return
		if node_id != "entry" and int(node.get("floor", 0)) < last_floor and (node.get("next", []) as Array).is_empty():
			_failures.append("run %d has a forward route dead end" % iteration)
			return

	if last_floor != 16:
		_failures.append("run %d has %d floors; expected 16" % [iteration, last_floor])
		return
	for floor in range(1, 16):
		var floor_node_count := 0
		for raw_node in nodes_by_id.values():
			var floor_node: Dictionary = raw_node
			if int(floor_node.get("floor", 0)) != floor:
				continue
			floor_node_count += 1
			if String(floor_node.get("type", "")) not in ["battle", "elite", "event", "supply"]:
				_failures.append("run %d floor %d has an unsupported pre-boss node type" % [iteration, floor])
				return
		if floor_node_count < 2 or floor_node_count > 5:
			_failures.append("run %d floor %d has %d nodes; expected 2-5" % [iteration, floor, floor_node_count])
			return
		_floor_width_counts[floor_node_count] = int(_floor_width_counts.get(floor_node_count, 0)) + 1
	for raw_node in nodes_by_id.values():
		var final_node: Dictionary = raw_node
		if int(final_node.get("floor", 0)) == 16 and String(final_node.get("type", "")) != "boss":
			_failures.append("run %d final floor is not a boss" % iteration)
			return
		if int(final_node.get("floor", 0)) < last_floor:
			_decision_node_count += 1
			if (final_node.get("next", []) as Array).size() >= 2:
				_branching_node_count += 1

	_check_no_extreme_cross_links(nodes_by_id, last_floor, iteration)
	_check_no_crossed_links(nodes_by_id, iteration)

func _check_no_extreme_cross_links(nodes_by_id: Dictionary, last_floor: int, iteration: int) -> void:
	for floor in range(1, last_floor):
		var source_nodes: Array[Dictionary] = []
		var target_nodes: Array[Dictionary] = []
		for raw_node in nodes_by_id.values():
			var node := raw_node as Dictionary
			if int(node.get("floor", -1)) == floor:
				source_nodes.append(node)
			elif int(node.get("floor", -1)) == floor + 1:
				target_nodes.append(node)
		if source_nodes.size() < 2 or target_nodes.size() < 2:
			continue
		source_nodes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("x", 0)) < int(b.get("x", 0)))
		target_nodes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("x", 0)) < int(b.get("x", 0)))
		var source_left: Dictionary = source_nodes.front()
		var source_right: Dictionary = source_nodes.back()
		var target_left_id := String((target_nodes.front() as Dictionary).get("id", ""))
		var target_right_id := String((target_nodes.back() as Dictionary).get("id", ""))
		if (source_left.get("next", []) as Array).has(target_right_id) or (source_right.get("next", []) as Array).has(target_left_id):
			_failures.append("run %d floor %d connects opposing extreme lanes" % [iteration, floor])
			return

func _check_no_crossed_links(nodes_by_id: Dictionary, iteration: int) -> void:
	var edges_by_floor: Dictionary = {}
	for raw_parent in nodes_by_id.values():
		var parent := raw_parent as Dictionary
		var parent_id := String(parent.get("id", ""))
		var floor := int(parent.get("floor", -1))
		for raw_child_id in parent.get("next", []):
			var child_id := String(raw_child_id)
			if not nodes_by_id.has(child_id):
				continue
			var child: Dictionary = nodes_by_id[child_id]
			if int(child.get("floor", -1)) != floor + 1:
				continue
			var floor_edges: Array = edges_by_floor.get(floor, [])
			floor_edges.append({"parent_id": parent_id, "child_id": child_id, "parent_x": int(parent.get("x", 0)), "child_x": int(child.get("x", 0))})
			edges_by_floor[floor] = floor_edges
	for floor_variant in edges_by_floor.keys():
		var edges: Array = edges_by_floor[floor_variant]
		for first_index in range(edges.size()):
			var first: Dictionary = edges[first_index]
			for second_index in range(first_index + 1, edges.size()):
				var second: Dictionary = edges[second_index]
				if String(first.get("parent_id", "")) == String(second.get("parent_id", "")) or String(first.get("child_id", "")) == String(second.get("child_id", "")):
					continue
				var source_order := int(first.get("parent_x", 0)) - int(second.get("parent_x", 0))
				var target_order := int(first.get("child_x", 0)) - int(second.get("child_x", 0))
				if source_order * target_order < 0:
					_failures.append("run %d floor %d contains crossed route links" % [iteration, int(floor_variant)])
					return

func _finish() -> void:
	var branching_ratio := float(_branching_node_count) / float(maxi(1, _decision_node_count))
	if branching_ratio < 0.25:
		_failures.append("generated routes branch at only %.1f%% of decision nodes" % (branching_ratio * 100.0))
	var common_widths := int(_floor_width_counts.get(3, 0)) + int(_floor_width_counts.get(4, 0))
	var rare_widths := int(_floor_width_counts.get(2, 0)) + int(_floor_width_counts.get(5, 0))
	if int(_floor_width_counts.get(2, 0)) == 0 or int(_floor_width_counts.get(5, 0)) == 0:
		_failures.append("generated routes did not exercise the full 2-5 node width range")
	if common_widths <= rare_widths:
		_failures.append("three- and four-node floors are not more common than two- and five-node floors")
	if _failures.is_empty():
		print("[RogueliteTowerGraphSmokeTest] PASS: 500 generated towers are connected and crossing-free; widths=%s; %.1f%% of decision nodes branch" % [str(_floor_width_counts), branching_ratio * 100.0])
		quit(0)
		return
	for failure in _failures:
		push_error("[RogueliteTowerGraphSmokeTest] %s" % failure)
	quit(1)
