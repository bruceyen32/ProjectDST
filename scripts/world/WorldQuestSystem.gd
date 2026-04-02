extends RefCounted
class_name WorldQuestSystem

static func load_quest_db(path: String) -> Dictionary:
	var result := {
		"ok": false,
		"quests": [],
		"errors": PackedStringArray(),
	}

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		result["errors"].append("WorldQuestSystem: failed to open quest file: %s" % path)
		return result

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		result["errors"].append("WorldQuestSystem: quest file root must be object: %s" % path)
		return result

	var root: Dictionary = parsed
	var quests_raw: Array = root.get("quests", [])
	var quests: Array = []
	for raw in quests_raw:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var quest: Dictionary = raw
		var quest_id := String(quest.get("id", "")).strip_edges()
		if quest_id.is_empty():
			continue
		quests.append({
			"id": quest_id,
			"title": String(quest.get("title", quest_id)),
			"description": String(quest.get("description", "")),
			"initial_state": String(quest.get("initial_state", "available")),
			"initial_stage": String(quest.get("initial_stage", "offer")),
		})

	if quests.is_empty():
		result["errors"].append("WorldQuestSystem: no valid quests found in %s" % path)
		return result

	result["ok"] = true
	result["quests"] = quests
	return result
