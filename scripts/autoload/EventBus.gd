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
var _party_unit_ids: PackedStringArray = PackedStringArray(["player_eir", "player_lena", "player_sister_lyra", "player_kade"])
var _party_inventories: Dictionary = {}
var _party_shared_bag_items: Array[String] = []
var _party_loadout_initialized: bool = false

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

# ─────────────────────────────────────────────────────────────
func _ready() -> void:
	pass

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
