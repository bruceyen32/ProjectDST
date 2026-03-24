## BattleUILayoutConfig.gd -- Shared HUD layout config for all battle scenes.
## Edit this resource once and all scenes using BattleUI.gd will reflect it.

class_name BattleUILayoutConfig
extends Resource

@export_group("Left Portrait Panel")
@export var portrait_left: float = 8.0
@export var portrait_top: float = 58.0
@export var portrait_width: float = 162.0
@export var portrait_height: float = 240.0

@export_group("Right Turn-Order Panel")
@export var right_margin: float = 8.0
@export var right_panel_width: float = 230.0
@export var turn_order_min_top: float = 84.0
@export var turn_order_height: float = 240.0
@export var turn_order_gap_below_battle_log: float = 12.0

@export_group("Common")
@export var panel_bottom_safe_margin: float = 12.0
