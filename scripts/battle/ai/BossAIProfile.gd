class_name BossAIProfile
extends EnemyAIProfile

## Boss 仍使用共用 profile，但可依 phase 覆寫其偏好和行為。

@export var phases: Array[BossPhaseProfile] = []
@export var behavior_modules: Array[BossBehaviorModule] = []
