class_name EnemyBehaviorModifier
extends Resource

## 可疊加於共用 profile 的單位特化點。
## 後續 scorer / generator 會呼叫這些 hook；modifier 不得直接修改 BattleManager。

@export var modifier_id: String = ""
@export_multiline var description: String = ""
@export var enabled: bool = true

func adjust_score(_context: EnemyAIContext, _action: EnemyActionPlan, base_score: float) -> float:
	return base_score

func can_generate_action(_context: EnemyAIContext, _action_type: int) -> bool:
	return true

## 特殊單位可覆寫此 hook 產生專屬候選；候選仍會交給共通 validator / executor。
func generate_actions(_context: EnemyAIContext) -> Array[EnemyActionPlan]:
	return []
