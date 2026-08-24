class_name EnemyAIProfile
extends Resource

## 共用敵人職能資料。profile 只描述偏好，不直接執行戰鬥規則。

@export_group("Identity")
@export var profile_id: String = "pressure_melee"
@export var display_name: String = "Pressure Melee"
@export_multiline var description: String = ""
@export var is_protection_target: bool = false

## 供 EnemyActionScorer 使用的資料權重；未指定的權重一律視為 0。
@export_group("Utility")
@export var utility_weights: Dictionary = {
	"damage": 1.0,
	"kill": 2.0,
	"position": 0.5,
	"survival": 0.5,
	"teamwork": 0.0,
}

## 這些 modifier 是共用 profile 預設附帶的特化行為。
@export_group("Defaults")
@export var default_modifiers: Array[EnemyBehaviorModifier] = []
## 舊資料相容欄位。新設定請直接使用 default_modifiers。
@export_storage var default_modifier_ids: Array[String] = []

## 每個 profile 可限制獨立移動候選數，避免大地圖候選爆炸。
@export_group("Planning")
@export_range(1, 32, 1) var movement_candidate_limit: int = 8
