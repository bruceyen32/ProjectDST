extends "res://scripts/battle/BaseBattleLevelScene.gd"

const TEST_LEVEL_MENU_SCENE := "res://scenes/ui/TestLevelSelectScene.tscn"

@export var difficulty_index: int = 1
@export var enable_hex_mode: bool = true

## Hex grid map radius (axial). Controls hex-bounded area size.
## Only used when enable_hex_mode = true.
@export var map_radius: int = 8

## Rectangle map width / height. Only used when enable_hex_mode = false.
@export var map_width: int = 12
@export var map_height: int = 12

## Maximum elevation band (0 = flat, 1–3 = height layers).
@export var max_elevation: int = 1

## Hill centre dispersion (0.0 = tightly clustered plateaus, 1.0 = widely separated peaks).
@export_range(0.0, 1.0, 0.1) var hill_dispersion: float = 1

func _ready() -> void:
	level_config = _build_runtime_random_level()
	super._ready()
	if battle_ui != null and battle_ui.has_method("set_victory_return"):
		battle_ui.set_victory_return(TEST_LEVEL_MENU_SCENE, "返回測試關卡選單")

func _get_default_level_config() -> LevelConfigData:
	return level_config

func _build_runtime_random_level() -> LevelConfigData:
	_unit_data_by_id = UnitDataCsvLoader.load_units(UNIT_DATA_CSV)
	if _unit_data_by_id.is_empty():
		push_error("No unit data loaded from CSV: %s" % UNIT_DATA_CSV)
		return LevelConfigData.new()
	_load_rng_settings()
	_rng_default_difficulty_idx = clampi(difficulty_index, 0, _rng_difficulty_defs.size() - 1)

	var gen = RandomMapGeneratorScript.new()
	gen.hex_mode = enable_hex_mode
	if enable_hex_mode:
		gen.map_width = map_radius * 2 + 1
		gen.map_height = map_radius * 2 + 1
	else:
		gen.map_width = map_width
		gen.map_height = map_height
	gen.max_elevation = max_elevation
	gen.hill_dispersion = hill_dispersion
	gen.hill_density = 0.1
	gen.allow_obstacles = false
	gen.obstacle_density = 0.12
	gen.ramp_density = 0.60
	gen.surface_coverage = 0.25
	gen.cluster_strength = 0.20
	var allowed_surfaces: Array[String] = ["oil", "water"]
	var player_ids: Array[String] = ["player_eir", "player_lena", "player_sister_lyra", "player_kade"]
	var enemy_ids: Array[String] = _build_random_enemy_ids(_get_selected_enemy_count())
	gen.allowed_surfaces = allowed_surfaces
	gen.player_unit_ids = player_ids
	gen.enemy_unit_ids = enemy_ids
	gen.attack_direction = RandomMapGeneratorScript.ATTACK_DIR_RANDOM
	return gen.generate()
