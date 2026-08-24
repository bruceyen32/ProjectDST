class_name EnemyAIBehaviorRule
extends Resource

## 將設計用 behavior tag 對應到可重用的 profile 與預設 modifier。

@export var behavior_tag: String = ""
@export var profile: EnemyAIProfile = null
@export var default_modifiers: Array[EnemyBehaviorModifier] = []

