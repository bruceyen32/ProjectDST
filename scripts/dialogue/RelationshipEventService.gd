class_name RelationshipEventService
extends RefCounted

const MIN_VALUE := -100
const MAX_VALUE := 100
const MAX_RECENT_EVENTS := 16
const RECENT_BATTLE_WINDOW := 2

const EVENT_DELTAS := {
	"rescued_ally": {"affinity": 5, "respect": 4, "debt": 6},
	"guarded_ally": {"affinity": 3, "respect": 3},
	"combo_assist": {"affinity": 2, "respect": 4},
	"friendly_fire_surface": {"affinity": -3, "tension": 6},
	"abandoned_ally": {"affinity": -5, "respect": -4, "tension": 7},
	"quest_alignment": {"affinity": 3, "respect": 2},
	"quest_conflict": {"affinity": -2, "tension": 5},
	"boss_victory_together": {"affinity": 4, "respect": 6, "tension": -2},
}

static func canonical_pair(first_unit_id: String, second_unit_id: String) -> String:
	var ids := [first_unit_id.strip_edges().to_lower(), second_unit_id.strip_edges().to_lower()]
	if ids[0].is_empty() or ids[1].is_empty() or ids[0] == ids[1]:
		return ""
	ids.sort()
	return "%s|%s" % ids

static func default_pair_state() -> Dictionary:
	return {"affinity": 0, "respect": 0, "tension": 0, "debt": 0, "recent_events": [], "last_updated_floor": 0}

static func normalize_store(raw_store: Variant) -> Dictionary:
	var result: Dictionary = {}
	if typeof(raw_store) != TYPE_DICTIONARY:
		return result
	for raw_key in (raw_store as Dictionary).keys():
		var parts := String(raw_key).split("|", false)
		if parts.size() != 2:
			continue
		var key := canonical_pair(parts[0], parts[1])
		if key.is_empty() or typeof((raw_store as Dictionary)[raw_key]) != TYPE_DICTIONARY:
			continue
		var source: Dictionary = (raw_store as Dictionary)[raw_key]
		var row := default_pair_state()
		for stat in ["affinity", "respect", "tension", "debt"]:
			row[stat] = clampi(int(source.get(stat, 0)), MIN_VALUE, MAX_VALUE)
		row["last_updated_floor"] = maxi(0, int(source.get("last_updated_floor", 0)))
		row["recent_events"] = _normalize_events(source.get("recent_events", []))
		result[key] = row
	return result

static func apply_event(raw_store: Variant, event: Dictionary, floor: int, battle_serial: int) -> Dictionary:
	var store := normalize_store(raw_store)
	var first := String(event.get("first_unit_id", event.get("actor_unit_id", "")))
	var second := String(event.get("second_unit_id", event.get("target_unit_id", "")))
	var pair_key := canonical_pair(first, second)
	if pair_key.is_empty():
		return store
	var event_id := String(event.get("relationship_event_id", event.get("type", ""))).strip_edges().to_lower()
	if event_id.is_empty():
		return store
	var row: Dictionary = (store.get(pair_key, default_pair_state()) as Dictionary).duplicate(true)
	var unique_id := String(event.get("event_id", "%s:%d:%d" % [event_id, battle_serial, (row.get("recent_events", []) as Array).size()]))
	for existing in row.get("recent_events", []):
		if typeof(existing) == TYPE_DICTIONARY and String((existing as Dictionary).get("event_id", "")) == unique_id:
			return store
	var deltas: Dictionary = EVENT_DELTAS.get(event_id, {})
	for stat in ["affinity", "respect", "tension", "debt"]:
		row[stat] = clampi(int(row.get(stat, 0)) + int(deltas.get(stat, 0)), MIN_VALUE, MAX_VALUE)
	var recent: Array = row.get("recent_events", [])
	recent.append({"event_id": unique_id, "relationship_event_id": event_id, "battle_serial": battle_serial, "floor": floor})
	while recent.size() > MAX_RECENT_EVENTS:
		recent.pop_front()
	row["recent_events"] = recent
	row["last_updated_floor"] = maxi(0, floor)
	store[pair_key] = row
	return store

static func recent_event_ids(pair_state: Dictionary, current_battle_serial: int) -> Array[String]:
	var result: Array[String] = []
	for raw in pair_state.get("recent_events", []):
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var event: Dictionary = raw
		if current_battle_serial - int(event.get("battle_serial", current_battle_serial)) > RECENT_BATTLE_WINDOW:
			continue
		var event_id := String(event.get("relationship_event_id", "")).strip_edges().to_lower()
		if not event_id.is_empty() and not result.has(event_id):
			result.append(event_id)
	return result

static func _normalize_events(raw_events: Variant) -> Array:
	var result: Array = []
	if typeof(raw_events) != TYPE_ARRAY:
		return result
	for raw in raw_events:
		if typeof(raw) == TYPE_DICTIONARY:
			result.append((raw as Dictionary).duplicate(true))
	if result.size() > MAX_RECENT_EVENTS:
		result = result.slice(result.size() - MAX_RECENT_EVENTS)
	return result
