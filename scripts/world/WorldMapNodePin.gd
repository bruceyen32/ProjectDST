## WorldMapNodePin.gd
## 世界地圖上的節點圖釘。
## 使用 @tool 標記，可在 Godot 編輯器中直接拖曳定位、並在 Inspector 中設定 node_data。
## 繪製方式：以 node_data.node_type 決定圓形顏色，以遊戲狀態決定外框樣式。
## 點擊事件由上層 WorldMapScene 統一處理。

@tool
class_name WorldMapNodePin
extends Node2D

const _WorldNodeDataClass = preload("res://scripts/world/WorldNodeData.gd")

## 圖釘半徑（像素）
const PIN_RADIUS    := 18.0
const LABEL_SIZE    := 12
const LABEL_OFFSET  := 26.0

## 節點資料資源（在 Inspector 中指定對應的 .tres 檔）
@export var node_data: _WorldNodeDataClass = null:
	set(v):
		node_data = v
		queue_redraw()

## 目前視覺狀態，由 WorldMapScene 呼叫 set_display_state() 更新
var _state: String = "normal"  # "normal" | "current" | "reachable" | "locked"

func set_display_state(state: String) -> void:
	_state = state
	queue_redraw()

func get_node_id() -> String:
	if node_data == null:
		return ""
	return node_data.node_id

func _draw() -> void:
	var type       := "wild"
	var label_text := "?"

	if node_data != null:
		type = node_data.node_type
		label_text = node_data.display_name if not node_data.display_name.is_empty() \
				else node_data.node_id

	# ── 基底填色（依類型）────────────────────────────────────
	var fill: Color
	match type:
		"town":       fill = Color(0.94, 0.84, 0.48)
		"stronghold": fill = Color(0.88, 0.40, 0.40)
		"encounter":  fill = Color(0.46, 0.72, 0.90)
		_:            fill = Color(0.56, 0.80, 0.48)   # wild

	var border: Color = fill.darkened(0.30)

	# ── 依狀態覆寫顏色 ───────────────────────────────────────
	match _state:
		"current":
			fill   = Color(1.0, 0.88, 0.28)
			border = Color(0.84, 0.60, 0.02)
		"reachable":
			border = Color(0.28, 0.90, 0.36)
		"locked":
			fill   = fill.darkened(0.45)
			border = Color(0.40, 0.40, 0.40)

	# ── 陰影 ─────────────────────────────────────────────────
	draw_circle(Vector2(2.0, 3.0), PIN_RADIUS, Color(0.0, 0.0, 0.0, 0.22))

	# ── 圓形主體 ─────────────────────────────────────────────
	draw_circle(Vector2.ZERO, PIN_RADIUS, fill)
	draw_circle(Vector2.ZERO, PIN_RADIUS - 3.5, fill.lightened(0.16))

	# ── 外框（32 段折線模擬圓弧） ────────────────────────────
	const SEGS := 32
	for i in range(SEGS):
		var a1 := float(i)     / float(SEGS) * TAU
		var a2 := float(i + 1) / float(SEGS) * TAU
		draw_line(
			Vector2(cos(a1), sin(a1)) * (PIN_RADIUS - 1.8),
			Vector2(cos(a2), sin(a2)) * (PIN_RADIUS - 1.8),
			border, 3.0, true
		)

	# ── 外圍光環（current / reachable）──────────────────────
	if _state in ["current", "reachable"]:
		var ring_col := Color(1.0, 0.90, 0.30, 0.75) \
				if _state == "current" else Color(0.28, 0.90, 0.38, 0.65)
		var outer_r := PIN_RADIUS + 6.0
		for i in range(SEGS):
			var a1 := float(i)     / float(SEGS) * TAU
			var a2 := float(i + 1) / float(SEGS) * TAU
			draw_line(
				Vector2(cos(a1), sin(a1)) * outer_r,
				Vector2(cos(a2), sin(a2)) * outer_r,
				ring_col, 2.0, true
			)

	# ── 中央類型圖示字符 ─────────────────────────────────────
	var icon := ""
	match type:
		"town":       icon = "城"
		"stronghold": icon = "敵"
		"encounter":  icon = "！"
		_:            icon = "野"

	var font      := ThemeDB.fallback_font
	var char_size := font.get_string_size(icon, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
	draw_string(font, Vector2(-char_size.x * 0.5, char_size.y * 0.38),
			icon, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.08, 0.08, 0.08, 0.92))

	# ── 地名標籤（圓圈下方）─────────────────────────────────
	if label_text.length() > 0:
		var ts := font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE)
		var lx := -ts.x * 0.5
		var ly :=  PIN_RADIUS + LABEL_OFFSET
		draw_rect(
			Rect2(lx - 4.0, ly - ts.y - 1.0, ts.x + 8.0, ts.y + 4.0),
			Color(0.0, 0.0, 0.0, 0.55), true
		)
		draw_string(font, Vector2(lx, ly), label_text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_SIZE, Color.WHITE)
