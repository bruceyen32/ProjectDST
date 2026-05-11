# 敵人實裝計劃

## Phase 1：CSV 欄位擴展與舊敵人轉用（P0-P1）

### P0 準備工作
- **確認 UnitDataCsvLoader 可讀取新欄位**
  - 檔案：`scripts/units/UnitDataCsvLoader.gd`
  - 工時：1 小時
  - 目標：新增敵人家族與 REL 欄位時載入不出錯

- **向 unit_data.csv 新增敵人設計層欄位**
  - 檔案：`resources/units/unit_data.csv`
  - 工時：30 分鐘
  - 新增欄位：`enemy_family` | `core_question_rel` | `level_band` | `ai_behavior_tag`
  - 放置位置：`skills` 欄之後
  - 備註：避免破壞現有欄位

### P1 實裝任務
1. **轉移舊敵人至新家族分類**
   - 工時：15 分鐘 / 次
   - enemy_warrior → 壓迫型（REL-001）
   - enemy_goblin_shieldbearer → 防禦型（REL-005）
   - enemy_archer_scout → 反機動型（REL-006）

2. **新增新敵人 ID**
   - enemy_trap_thrower (ENM-007)
   - enemy_resonance_core (ENM-008)
   - 工時：30 分鐘 / 個

3. **建立敵人技能對應表**
   - 檔案：`resources/units/skills/enemy_skill_data.csv`
   - 紀錄每個敵人的技能 ID 與施放邏輯
   - 工時：1 小時

### P1 測試驗證
- **建立測試戰場 1**：只含 enemy_warrior
  - 檔案：`resources/levels/test_enemy_warrior_level.tres`
  - 工時：30 分鐘
  - 目標：驗證舊敵人轉用流程無誤

- **建立測試戰場 2**：敵人混搭 (warrior + archer)
  - 檔案：`resources/levels/test_mixed_enemy_level.tres`
  - 工時：45 分鐘
  - 目標：驗證敵人組合能正常生成

---

## Phase 2：敵人 AI 行為架構（P3-P4）

### P3 基礎架構
1. **建立敵人 AI 基礎模板**
   - 檔案：`scripts/battle/enemies/BaseEnemyAI.gd`
   - 工時：2 小時
   - 內容：所有敵人 AI 的父類，定義虛擬方法
   - 核心方法：`select_action()` | `get_priority_targets()`

2. **為 enemy_warrior 定義行為腳本**
   - 檔案：`scripts/battle/enemies/WarriorEnemyAI.gd`
   - 工時：2 小時
   - 邏輯：實現血量競速檢查（前 2 回合全力進攻，後進入冷卻）

### P4 高級行為
1. **為 enemy_trap_thrower 定義地形殺行為**
   - 檔案：`scripts/battle/enemies/TrapThrowerEnemyAI.gd`
   - 工時：2.5 小時
   - 難度：高
   - 邏輯：先推向邊界、檢查邊界條件、執行投擲
   - 依賴：邊界檢查、可讀前兆系統

2. **為 enemy_resonance_core 定義元素反應邏輯**
   - 檔案：`scripts/battle/enemies/ResonanceCoreEnemyAI.gd`
   - 工時：2.5 小時
   - 難度：高
   - 邏輯：計數本回合元素反應次數、回合末反噬、護盾生成

### 動態 AI 工廠
- **建立 EnemyAIFactory**
  - 檔案：`scripts/battle/enemies/EnemyAIFactory.gd`
  - 工時：1 小時
  - 功能：根據 `ai_behavior_tag` 動態建立對應敵人 AI 實例
  - 集成點：`BattleUnit._ready()`

---

## Phase 3：技能與平衡（P5-P6）

### P5 敵人技能完善
1. **補全敵人技能選擇邏輯**
   - 工時：2 小時
   - 檔案：`resources/units/skills/enemy_skill_data.csv`
   - 目標：敵人能根據戰局動態選技能

2. **建立敵人平衡測試場景集**
   - 工時：4 小時
   - 涵蓋所有 REL 考題與敵人組合
   - 每個場景測試一到兩個核心機制

### P6 數據驅動優化
1. **分析敵人與玩家技能平衡度**
   - 工時：2 小時
   - 產出：平衡分析報告（找出過強/過弱的機制）

2. **根據測試調整敵人數值與行為**
   - 工時：2-4 小時
   - 檔案修改：`unit_data.csv` + 各敵人 logic 腳本
   - 循環迭代直到各職業平衡達標

---

## 關鍵整合點

### BattleUnit 修改
在 `scripts/units/BattleUnit.gd` 的 `_ready()` 中新增：
```gdscript
if data and data.team == 1:  # 如果是敵人
    var ai = EnemyAIFactory.create_ai(data.ai_behavior_tag)
    ai.owner_unit = self
    add_child(ai)
```
效果：敵人生成時自動取得 AI 邏輯，無需修改 BattleManager。

### UnitDataCsvLoader 修改
在 `load_units()` 方法中新增欄位解析：
```gdscript
d.enemy_family = _value_by_name(header, row, "enemy_family")
d.core_question_rel = _value_by_name(header, row, "core_question_rel")
d.level_band = _value_by_name(header, row, "level_band")
d.ai_behavior_tag = _value_by_name(header, row, "ai_behavior_tag")
```

---

## 時間表概覽

| 階段 | 重點 | 總工時 | 難度 |
|------|------|--------|------|
| Phase 1 | CSV 擴展 + 舊敵人轉用 + 新敵人基礎 | 3-4 小時 | 低 |
| Phase 2 | AI 架構 + 敵人行為腳本 | 6-8 小時 | 中~高 |
| Phase 3 | 技能與平衡迭代 | 4-6 小時 | 中 |
| **合計** | | **13-18 小時** | |

---

## 下一步建議

1. **立刻開始**：Phase 1 P0（UnitDataCsvLoader 確認）
2. **驗收條件**：新增欄位後 CSV 載入不出錯
3. **無阻擋因素**：現有代碼結構支援非破壞性擴展
