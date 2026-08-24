class_name EnemyAIUnitConfig
extends Resource

## 單一敵人的 AI 設定。企劃可直接在 Inspector 指定共用職能與特化行為。

@export_group("Identity")
@export var config_id: String = ""
@export var behavior_tag: String = ""

@export_group("Behavior")
@export var profile: EnemyAIProfile = null
@export var modifiers: Array[EnemyBehaviorModifier] = []
