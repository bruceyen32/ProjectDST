## SurfaceData.gd — 地表元素資料定義
## 描述地表對 AP、位移與狀態的影響

class_name SurfaceData
extends Resource

@export var surface_id: String = "none"
@export var display_name: String = "一般地面"
@export var description: String = ""

# 移動成本倍率：1.0 = 正常，2.0 = 走一格成本加倍
@export var move_cost_multiplier: float = 1.0

# 站在該格是否免疫推拉位移
@export var displacement_immune: bool = false

# 主動移動滑倒機率（0.0 ~ 1.0）
@export var slip_chance: float = 0.0

# 踩踏時即時傷害（0 = 無）
@export var step_damage: int = 0

# 踩踏時觸發麻痺機率（0.0 ~ 1.0）
@export var paralysis_chance: float = 0.0

# 是否阻擋遠程視線（例如蒸汽雲）
@export var blocks_line_of_sight: bool = false

# 顯示用標籤（例如 "潮濕"、"燃燒"）
@export var tags: PackedStringArray = PackedStringArray()

# 盤面渲染著色（與地板底色混合）
@export var tint: Color = Color(0.0, 0.0, 0.0, 0.0)
