## WorldNodeData.gd
## 世界地圖節點資料資源類別。
## 每個節點以獨立的 .tres 檔案儲存，可在 Godot 編輯器 Inspector 中直接設定。
## 在場景中掛載至 WorldMapNodePin 節點上使用。

@tool
class_name WorldNodeData
extends Resource

## 節點唯一識別 ID（必填，配合事件 DB 中的節點參照一致）
@export var node_id: String = ""

## 顯示在地圖圖釘下方的地名
@export var display_name: String = ""

## 節點類型（影響圖釘顏色與玩法邏輯）
@export_enum("town", "wild", "encounter", "stronghold") var node_type: String = "wild"

## 玩家抵達此節點時顯示的描述文字
@export_multiline var description: String = ""

## 從此節點可直接前往的相鄰節點 ID 清單
@export var connected_node_ids: PackedStringArray = PackedStringArray()

## 移動至此節點的糧食消耗（此節點所有出邊的預設值）
@export var move_cost_supplies: int = 1

## 移動至此節點的時間消耗（天）
@export var move_cost_time: int = 1

## 抵達此節點時觸發的事件 ID 清單（對應 world_events.json 中的 event.id）
@export var node_event_ids: PackedStringArray = PackedStringArray()

## 是否為遊戲起始節點（WorldMapScene 啟動時從此節點開始）
@export var is_start_node: bool = false

## 是否初始可見（false = 需特定劇情條件才會出現在地圖上）
@export var unlocked_by_default: bool = true
