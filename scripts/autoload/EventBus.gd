## EventBus.gd — 全域事件總線（AutoLoad 單例）
## 所有系統透過此訊號解耦通訊，避免直接節點引用

extends Node

const InventoryClass = preload("res://scripts/units/Inventory.gd")
const UnitDataClass = preload("res://scripts/units/UnitData.gd")
const EquipmentDataCsvLoader = preload("res://scripts/units/EquipmentDataCsvLoader.gd")
const STARTER_BAG_ITEMS: Array[String] = [
	"iron_helm",
	"sage_hood",
	"rogue_mask",
	"iron_sword",
	"training_blade",
	"storm_bow",
	"fire_staff",
	"kite_shield",
	"spellbook",
	"parrying_dagger",
	"leather_armor",
	"chainmail",
	"mages_robe",
	"war_gauntlets",
	"rogue_gloves",
	"pilgrim_gloves",
	"swift_boots",
	"iron_greaves",
	"field_boots",
	"focus_charm",
	"prayer_beads",
	"bronze_ring",
	"silver_ring",
	"pathfinder_cloak",
	"warded_cloak",
]

var _pending_combat_init_payload: Dictionary = {}
var _pending_world_map_entry_options: Dictionary = {}
var _pending_location_entry_name: String = ""   # 進入城鎮 / 紮營時帶入的地點顯示名稱
var _quest_states: Dictionary = {}
var _quest_defaults: Dictionary = {}
var _party_unit_ids: PackedStringArray = PackedStringArray(["player_eir", "player_lena", "player_sister_lyra", "player_kade"])
var _party_inventories: Dictionary = {}
var _party_shared_bag_items: Array[String] = []
var _party_loadout_initialized: bool = false
var _cursor_mode: String = "move"
var _cursor_textures: Dictionary = {}

# ── 戰鬥流程 ──────────────────────────────────────────────────
@warning_ignore("unused_signal")
signal battle_started()
@warning_ignore("unused_signal")
signal battle_ended(winner: String)          # "player" | "enemy"
@warning_ignore("unused_signal")
signal round_started(round_number: int)
@warning_ignore("unused_signal")
signal turn_started(unit: Node)
@warning_ignore("unused_signal")
signal turn_ended(unit: Node)

# ── 單位行動 ──────────────────────────────────────────────────
@warning_ignore("unused_signal")
signal unit_moved(unit: Node, from_cell: Vector2i, to_cell: Vector2i)
@warning_ignore("unused_signal")
signal unit_attacked(attacker: Node, target: Node, damage: int)
@warning_ignore("unused_signal")
signal unit_used_skill(unit: Node, skill_id: String, targets: Array)
@warning_ignore("unused_signal")
signal unit_died(unit: Node)
@warning_ignore("unused_signal")
signal unit_hp_changed(unit: Node, old_hp: int, new_hp: int)
@warning_ignore("unused_signal")
signal unit_ap_changed(unit: Node, old_ap: int, new_ap: int)

# ── UI 互動 ───────────────────────────────────────────────────
@warning_ignore("unused_signal")
signal cell_hovered(cell: Vector2i)
@warning_ignore("unused_signal")
signal cell_clicked(cell: Vector2i)
@warning_ignore("unused_signal")
signal mouse_world_hovered(world_pos: Vector2, cell: Vector2i)
@warning_ignore("unused_signal")
## 攜帶格子座標（供障礙判斷）及格子local空間像素位置（供精確移動）
signal camp_world_clicked(world_pos: Vector2, cell: Vector2i)
@warning_ignore("unused_signal")
signal unit_selected(unit: Node)
@warning_ignore("unused_signal")
signal unit_deselected()
@warning_ignore("unused_signal")
signal action_menu_requested(unit: Node)
@warning_ignore("unused_signal")
signal action_cancelled()

# ── 地圖系統 ──────────────────────────────────────────────────
@warning_ignore("unused_signal")
signal tile_highlight_requested(cells: Array, mode: String)
@warning_ignore("unused_signal")
signal tile_highlight_cleared()
@warning_ignore("unused_signal")
signal quest_updated(quest_id: String, state: String, stage: String)

# ─────────────────────────────────────────────────────────────
func _ready() -> void:
	_build_cursor_textures()
	set_cursor_mode("move")

func set_cursor_mode(mode: String) -> void:
	var normalized := mode.strip_edges().to_lower()
	if normalized.is_empty():
		normalized = "move"
	if normalized == "default":
		normalized = "move"
	if normalized == _cursor_mode:
		return
	_cursor_mode = normalized
	if _cursor_textures.has(normalized):
		Input.set_custom_mouse_cursor(_cursor_textures[normalized], Input.CURSOR_ARROW, Vector2(2, 2))
		return
	if _cursor_textures.has("move"):
		_cursor_mode = "move"
		Input.set_custom_mouse_cursor(_cursor_textures["move"], Input.CURSOR_ARROW, Vector2(2, 2))
	else:
		Input.set_custom_mouse_cursor(null, Input.CURSOR_ARROW)

func get_cursor_mode() -> String:
	return _cursor_mode

func _build_cursor_textures() -> void:
	_cursor_textures.clear()
	_cursor_textures["move"] = _build_move_cursor_texture()
	_cursor_textures["battle"] = _build_battle_cursor_texture()
	_cursor_textures["dialogue"] = _build_dialogue_cursor_texture()

func _build_move_cursor_texture() -> Texture2D:
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var edge := Color(0.08, 0.1, 0.08, 0.95)
	var fill := Color(0.45, 0.95, 0.48, 0.95)
	for y in range(2, 20):
		var max_x := int(2 + y * 0.55)
		for x in range(2, mini(max_x, 14)):
			img.set_pixel(x, y, edge)
	for y in range(3, 18):
		var max_x := int(3 + y * 0.52)
		for x in range(3, mini(max_x, 13)):
			img.set_pixel(x, y, fill)
	for y in range(13, 20):
		for x in range(9, 13):
			img.set_pixel(x, y, edge)
	for y in range(14, 20):
		for x in range(10, 12):
			img.set_pixel(x, y, fill)
	return ImageTexture.create_from_image(img)

func _build_battle_cursor_texture() -> Texture2D:
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var edge := Color(0.12, 0.04, 0.04, 0.96)
	var fill := Color(0.97, 0.35, 0.3, 0.96)
	var c := Vector2i(12, 12)
	for i in range(4, 21):
		img.set_pixel(i, 12, edge)
		img.set_pixel(12, i, edge)
	for i in range(5, 20):
		img.set_pixel(i, 12, fill)
		img.set_pixel(12, i, fill)
	for y in range(6, 19):
		for x in range(6, 19):
			var d := Vector2(x - c.x, y - c.y).length()
			if d >= 5.2 and d <= 6.4:
				img.set_pixel(x, y, edge)
			elif d >= 5.4 and d <= 6.0:
				img.set_pixel(x, y, fill)
	for y in range(10, 15):
		for x in range(10, 15):
			if Vector2(x - c.x, y - c.y).length() <= 1.8:
				img.set_pixel(x, y, fill)
	return ImageTexture.create_from_image(img)

func _build_dialogue_cursor_texture() -> Texture2D:
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.0, 0.0, 0.0, 0.0))
	var edge := Color(0.12, 0.11, 0.05, 0.96)
	var fill := Color(0.98, 0.88, 0.36, 0.96)
	for y in range(3, 16):
		for x in range(3, 21):
			if x == 3 or x == 20 or y == 3 or y == 15:
				img.set_pixel(x, y, edge)
			else:
				img.set_pixel(x, y, fill)
	for y in range(15, 20):
		var start_x := 9 + (y - 15)
		for x in range(start_x, 15):
			if x == start_x or y == 19:
				img.set_pixel(x, y, edge)
			else:
				img.set_pixel(x, y, fill)
	for y in [7, 10, 13]:
		for x in range(7, 17):
			img.set_pixel(x, y, edge)
	return ImageTexture.create_from_image(img)

func set_pending_combat_init_payload(payload: Dictionary) -> void:
	_pending_combat_init_payload = payload.duplicate(true)

func consume_pending_combat_init_payload() -> Dictionary:
	var payload := _pending_combat_init_payload.duplicate(true)
	_pending_combat_init_payload.clear()
	return payload

func peek_pending_combat_init_payload() -> Dictionary:
	return _pending_combat_init_payload.duplicate(true)

func set_pending_world_map_entry_options(options: Dictionary) -> void:
	_pending_world_map_entry_options = options.duplicate(true)

func consume_pending_world_map_entry_options() -> Dictionary:
	var options := _pending_world_map_entry_options.duplicate(true)
	_pending_world_map_entry_options.clear()
	return options

func set_pending_location_entry_name(location_name: String) -> void:
	_pending_location_entry_name = location_name

func consume_pending_location_entry_name() -> String:
	var name := _pending_location_entry_name
	_pending_location_entry_name = ""
	return name

func register_world_quests(quest_defs: Array) -> void:
	for raw in quest_defs:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var quest: Dictionary = raw
		var quest_id := String(quest.get("id", "")).strip_edges()
		if quest_id.is_empty():
			continue
		_quest_defaults[quest_id] = {
			"state": String(quest.get("initial_state", "available")).strip_edges(),
			"stage": String(quest.get("initial_stage", "offer")).strip_edges(),
		}
		if _quest_states.has(quest_id):
			continue
		_quest_states[quest_id] = {
			"state": String(quest.get("initial_state", "available")).strip_edges(),
			"stage": String(quest.get("initial_stage", "offer")).strip_edges(),
		}

func ensure_quest_exists(quest_id: String, initial_state: String = "available", initial_stage: String = "offer") -> void:
	var qid := quest_id.strip_edges()
	if qid.is_empty() or _quest_states.has(qid):
		return
	if not _quest_defaults.has(qid):
		_quest_defaults[qid] = {
			"state": initial_state.strip_edges(),
			"stage": initial_stage.strip_edges(),
		}
	_quest_states[qid] = {
		"state": initial_state.strip_edges(),
		"stage": initial_stage.strip_edges(),
	}

func reset_quest(quest_id: String) -> void:
	var qid := quest_id.strip_edges()
	if qid.is_empty() or not _quest_defaults.has(qid):
		return
	var def_row: Dictionary = _quest_defaults[qid]
	_quest_states[qid] = {
		"state": String(def_row.get("state", "available")).strip_edges(),
		"stage": String(def_row.get("stage", "offer")).strip_edges(),
	}
	var row: Dictionary = _quest_states[qid]
	quest_updated.emit(qid, String(row.get("state", "")), String(row.get("stage", "")))

func reset_all_quests() -> void:
	for qid in _quest_defaults.keys():
		var quest_id := String(qid)
		var def_row: Dictionary = _quest_defaults[quest_id]
		_quest_states[quest_id] = {
			"state": String(def_row.get("state", "available")).strip_edges(),
			"stage": String(def_row.get("stage", "offer")).strip_edges(),
		}
		var row: Dictionary = _quest_states[quest_id]
		quest_updated.emit(quest_id, String(row.get("state", "")), String(row.get("stage", "")))

func get_quest_state_snapshot() -> Dictionary:
	return _quest_states.duplicate(true)

func load_quest_state_snapshot(snapshot: Dictionary) -> void:
	_quest_states.clear()
	for key in snapshot.keys():
		var quest_id := String(key)
		var raw: Variant = snapshot[key]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw
		_quest_states[quest_id] = {
			"state": String(row.get("state", "available")).strip_edges(),
			"stage": String(row.get("stage", "offer")).strip_edges(),
		}

func get_quest_state(quest_id: String) -> Dictionary:
	var qid := quest_id.strip_edges()
	if qid.is_empty() or not _quest_states.has(qid):
		return {}
	return (_quest_states[qid] as Dictionary).duplicate(true)

func get_quest_status_text(quest_id: String) -> String:
	var row := get_quest_state(quest_id)
	if row.is_empty():
		return "unknown"
	return "%s:%s" % [String(row.get("state", "")), String(row.get("stage", ""))]

func has_quest_stage(quest_id: String, stage: String) -> bool:
	var row := get_quest_state(quest_id)
	if row.is_empty():
		return false
	return String(row.get("stage", "")) == stage

func has_quest_state(quest_id: String, state: String) -> bool:
	var row := get_quest_state(quest_id)
	if row.is_empty():
		return false
	return String(row.get("state", "")) == state

func set_quest_state(quest_id: String, state: String) -> void:
	var qid := quest_id.strip_edges()
	if qid.is_empty() or not _quest_states.has(qid):
		return
	var row: Dictionary = _quest_states[qid]
	row["state"] = state.strip_edges()
	_quest_states[qid] = row
	quest_updated.emit(qid, String(row.get("state", "")), String(row.get("stage", "")))

func set_quest_stage(quest_id: String, stage: String) -> void:
	var qid := quest_id.strip_edges()
	if qid.is_empty() or not _quest_states.has(qid):
		return
	var row: Dictionary = _quest_states[qid]
	row["stage"] = stage.strip_edges()
	_quest_states[qid] = row
	quest_updated.emit(qid, String(row.get("state", "")), String(row.get("stage", "")))

func ensure_party_loadout_state(unit_data_by_id: Dictionary) -> void:
	if not _party_loadout_initialized:
		_seed_shared_bag_from_equipment_catalog()
		_party_loadout_initialized = true
	_ensure_starter_bag_items()

	for unit_id in _party_unit_ids:
		var uid := String(unit_id)
		if not _party_inventories.has(uid):
			_party_inventories[uid] = InventoryClass.new()

		if unit_data_by_id.has(uid):
			var unit_data: UnitDataClass = unit_data_by_id[uid]
			if unit_data != null:
				unit_data.inventory = _party_inventories[uid]

func reset_party_loadout_state(party_unit_ids: Array = []) -> void:
	_party_inventories.clear()
	_party_shared_bag_items.clear()
	_party_loadout_initialized = false
	set_party_unit_ids(party_unit_ids)
	_seed_shared_bag_from_equipment_catalog()
	_party_loadout_initialized = true
	_ensure_starter_bag_items()

func set_party_unit_ids(unit_ids: Array) -> void:
	var normalized := PackedStringArray()
	var keep: Dictionary = {}
	for raw in unit_ids:
		var uid := String(raw).strip_edges().to_lower()
		if uid.is_empty() or keep.has(uid):
			continue
		keep[uid] = true
		normalized.append(uid)
	_party_unit_ids = normalized
	for existing_id in _party_inventories.keys():
		if not keep.has(String(existing_id)):
			_party_inventories.erase(existing_id)

func add_party_unit_id(unit_id: String) -> void:
	var uid := unit_id.strip_edges().to_lower()
	if uid.is_empty() or _party_unit_ids.has(uid):
		return
	_party_unit_ids.append(uid)
	if not _party_inventories.has(uid):
		_party_inventories[uid] = InventoryClass.new()

func remove_party_unit_id(unit_id: String) -> void:
	var uid := unit_id.strip_edges().to_lower()
	if uid.is_empty():
		return
	_party_unit_ids.erase(uid)
	_party_inventories.erase(uid)

func has_party_unit_id(unit_id: String) -> bool:
	return _party_unit_ids.has(unit_id.strip_edges().to_lower())

func get_party_unit_ids() -> PackedStringArray:
	return _party_unit_ids.duplicate()

func get_party_shared_bag_items() -> Array[String]:
	return _party_shared_bag_items.duplicate()

func set_party_shared_bag_items(items: Array) -> void:
	_party_shared_bag_items.clear()
	for item in items:
		var id := String(item).strip_edges().to_lower()
		if not id.is_empty():
			_party_shared_bag_items.append(id)

func add_party_shared_bag_item(item_id: String) -> void:
	var normalized := item_id.strip_edges().to_lower()
	if normalized.is_empty() or _party_shared_bag_items.has(normalized):
		return
	_party_shared_bag_items.append(normalized)

func get_party_inventory(unit_id: String) -> InventoryClass:
	var uid := unit_id.strip_edges().to_lower()
	if not _party_inventories.has(uid):
		_party_inventories[uid] = InventoryClass.new()
	return _party_inventories[uid]

func _seed_shared_bag_from_equipment_catalog() -> void:
	_party_shared_bag_items.clear()
	var all_data: Dictionary = EquipmentDataCsvLoader.get_all()
	var ids: Array[String] = []
	for key in all_data.keys():
		ids.append(String(key))
	ids.sort()
	for id in ids:
		_party_shared_bag_items.append(String(id).strip_edges().to_lower())
	if _party_shared_bag_items.is_empty():
		for item_id in STARTER_BAG_ITEMS:
			_party_shared_bag_items.append(item_id)

func _ensure_starter_bag_items() -> void:
	var all_data: Dictionary = EquipmentDataCsvLoader.get_all()
	for item_id in STARTER_BAG_ITEMS:
		if _party_shared_bag_items.has(item_id):
			continue
		if all_data.has(item_id):
			_party_shared_bag_items.append(item_id)
