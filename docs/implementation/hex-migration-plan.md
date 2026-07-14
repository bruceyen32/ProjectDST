# 六角格系統逐步遷移計畫

## 階段 0 — 現有 Hex 基礎（已完成）

| 檔案 | 狀態 |
|------|------|
| `scripts/battle/HexGrid.gd` | ✅ 核心六角格（軸座標、A\*、reachable、繪圖） |
| `scripts/battle/HexMapGenerator.gd` | ✅ 地圖產生器 |
| `scripts/battle/HexTestScene.gd` | ✅ 測試場景 |

---

## 階段 1 — 補齊 HexGrid API 面

**目標**：讓 `HexGrid` 擁有 `IsoGrid` 被其他系統呼叫的全部公開方法

- `get_cell_polygon(cell)` — 用於點擊檢測
- `line_of_sight(from, to)` — 直線視野
- `get_cells_in_aoe(center, pattern, range)` — 範圍攻擊
- `is_within_bounds(cell)` — 邊界檢查
- `world_to_cell(pos)` → 改為 polygon-based
- `get_all_cells()` / `get_all_terrain_data()` — 遍歷介面
- 比對 IsoGrid 的 `get_reachable_cells` tiered AP buffer 行為

---

## 階段 2 — 底層資源與設定系統

**目標**：資源檔同時支援兩種座標系

- `LevelTileData.gd` — 支援 `Vector2i(q,r)`
- `LevelRegionData.gd` — 六角形 region 或 axial bounds
- `LevelConfigRuntime.gd` — 新增 `apply_to_hex_grid()`
- `LevelSpawnData.gd` / `LevelObjectData.gd` — 座標通用化

---

## 階段 3 — 輸入與鏡頭

**目標**：操作系統脫離對 `IsoGrid` 的依賴

- `GridInputHandler.gd` — duck typing 支援兩種 grid
- `MapCameraController.gd` — 調整六角地圖邊界計算
- `GridDepth.gd` — 統一 Hex 與 Iso 的 Z-order

---

## 階段 4 — 核心戰鬥系統（無狀態）

**目標**：遷移不持有戰鬥狀態的純邏輯系統

- `TargetingSystem.gd` — 改呼叫 hex API
- `CombatResolver.gd` — 確認無直接 grid 引用
- `SurfaceSystem.gd` — key 改 `"q,r"`，擴散改 hex BFS
- `BasicAttackSystem.gd` — 使用 hex reachable/LOS

---

## 階段 5 — AI 與狀態系統

**目標**：遷移持有回合狀態的系統

- `EnemyAI.gd` — grid 方法呼叫替換
- `scripts/battle/enemies/` — 逐一確認 subclass
- `StatusSystem.gd` — cell-based status 格式
- `BattlePassiveSystem.gd` — 同上
- `CampPathfinder.gd` — inject HexGrid

---

## 階段 6 — 隨機地圖產生器

**目標**：`RandomMapGenerator.gd`（1353 行）改輸出六角格地圖

- 保留演算法邏輯，改為 axial 座標
- 與 `HexMapGenerator.gd` 合併或擴充

---

## 階段 7 — 場景與 Orchestration

**目標**：高層場景管理切換到 HexGrid

- `BaseBattleLevelScene.gd` — `HexGrid.new()` + `apply_to_hex_grid()`
- `BattleManager.gd` — 操作 HexGrid 介面
- `BattleScene.gd` — 場景 tree 相容
- 所有測試場景逐一遷移

---

## 階段 8 — 內容與資料遷移

**目標**：`.tres` 級別設定檔座標從 Iso 轉為 Hex

- `resources/levels/*.tres`（約 14 個檔案）
- `LevelTileData.cell`、`LevelRegionData.from_cell/to_cell`、`LevelSpawnData.cell`、`LevelObjectData.cell`

---

## 依賴順序

```
階段 0 (✅ 已做)
  │
  ▼
階段 1 (HexGrid API 補齊) — 關鍵基礎
  │
  ▼
階段 2 + 3 (資源 + 輸入) — 可並行
  │
  ▼
階段 4 + 5 (戰鬥邏輯 + AI) — 核心玩法
  │
  ▼
階段 6 (隨機地圖) — 較大工程
  │
  ▼
階段 7 + 8 (場景 + 內容) — 收尾整合
```

## 注意事項

- **IsoGrid 在遷移完成前不可刪除**，兩者需能並存
- 每階段結束後執行 `HexTestScene` 確認基礎功能正常
- 階段 1 結束後，建議先挑最簡單的 `.tres` 做端到端測試
- 階段 5（AI）涉及最多檔案，最容易踩坑
- 全部完成後請刪除此檔案
