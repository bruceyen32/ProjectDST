class_name BossPhaseProfile
extends Resource

## Boss 單一階段的資料契約；具體觸發與行為會由 BossPhaseController 實作。

@export var phase_id: String = "phase_1"
@export var hp_ratio_threshold: float = 1.0
@export var minimum_round: int = 0
@export var intent_key: String = ""
@export var behavior_overrides: Dictionary = {}
@export var protected_unit_tags: Array[String] = []
@export var behavior_module_ids: Array[String] = []
