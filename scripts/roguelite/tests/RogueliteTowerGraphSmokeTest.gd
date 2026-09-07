extends SceneTree

var _failures: Array[String] = []

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var run = get_root().get_node_or_null("RogueliteRun")
	if run == null:
		_failures.append("RogueliteRun autoload is required")
		_finish()
		return
	for iteration in range(100):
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
		for raw_node in nodes_by_id.values():
			var floor_node: Dictionary = raw_node
			if int(floor_node.get("floor", 0)) != floor:
				continue
			if String(floor_node.get("type", "")) not in ["battle", "elite", "event", "supply"]:
				_failures.append("run %d floor %d has an unsupported pre-boss node type" % [iteration, floor])
				return
	for raw_node in nodes_by_id.values():
		var final_node: Dictionary = raw_node
		if int(final_node.get("floor", 0)) == 16 and String(final_node.get("type", "")) != "boss":
			_failures.append("run %d final floor is not a boss" % iteration)
			return

func _finish() -> void:
	if _failures.is_empty():
		print("[RogueliteTowerGraphSmokeTest] PASS: 100 generated towers are connected with no forward dead ends")
		quit(0)
		return
	for failure in _failures:
		push_error("[RogueliteTowerGraphSmokeTest] %s" % failure)
	quit(1)
