# 敵人 AI 企劃設定指南

目前單位戰鬥數值仍由 `resources/units/unit_data.csv` 提供；AI 行為則由本目錄的 Godot Resource 提供。這能讓企劃在 Inspector 調整 AI，而不影響既有單位數值與關卡載入流程。

## 常用編輯入口

- `unit_configs/`：敵人實際套用的共享 AI 組合。可指定 Profile 與額外 Modifier。
- `profiles/`：職能權重、保護目標角色與移動候選上限。
- `modifiers/`：單一戰術偏好的 metric 與加權值。
- `difficulties/`：各難度的候選數、每回合行動上限、技能最佳化與協作層級。
- `ai_unit_config_catalog.tres`：將 CSV 的敵人 ID 對應到共享 Unit Config。
- `ai_profile_catalog.tres`：舊 behavior tag 的 Profile／Modifier fallback 對照。
- `ai_difficulty_catalog.tres`：難度 Resource 與舊名稱 alias 對照。

## 新增或調整敵人

1. 優先重用 `unit_configs/` 中既有設定；需要新組合時再建立新的 `EnemyAIUnitConfig` Resource。
2. 在 `ai_unit_config_catalog.tres` 的 `configs` 加入新 Resource。
3. 在同一 Catalog 的 `aliases` 新增 `unit_data.csv` 敵人 ID → Config ID。
4. 若舊資料仍可能只提供 `ai_behavior_tag`，同步在 `ai_profile_catalog.tres` 加入對照規則。

只要單位成功解析到 `EnemyAIUnitConfig`，該 Config 就是權威設定；CSV 內舊有的 `ai_profile_id` 與 `ai_modifier_ids` 不會偷偷疊回來。缺少 Config 時才使用舊欄位與射程推導 fallback。

## 目前限制

- AI 仍會略過兩段式技能。
- `planning_depth` 目前保留為難度資料欄位；現行 Planner 每次只選擇下一個行動，執行後會重新觀測與評分。
- Profile 與 Boss phase 的權重使用 Dictionary；請沿用既有 key，避免拼字錯誤造成權重不生效。
