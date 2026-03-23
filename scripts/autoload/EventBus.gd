## EventBus.gd — 全域事件總線（AutoLoad 單例）
## 所有系統透過此訊號解耦通訊，避免直接節點引用

extends Node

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
