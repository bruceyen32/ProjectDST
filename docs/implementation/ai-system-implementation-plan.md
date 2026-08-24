# 戰鬥敵人 AI 系統實作規劃

## 1. 目標與非目標

本系統要讓敵人能在**不違反玩家戰鬥規則**的前提下，依敵人職能、Boss 機制與難度層級做出可讀、可反制且足夠難纏的決策。

必須滿足的企畫需求：

1. 多個敵人可共用同一個 AI；個別單位可在共用 AI 上疊加專屬行為。
2. Boss 可編寫專屬階段、前兆與特殊行為模式。
3. 難度可改變敵人的思考深度、目標選擇、技能最佳化與隊伍合作能力，而不是只提高數值。

非目標：第一版不做全局窮舉搜尋、不允許 AI 使用玩家不可用的規則、也不以隱藏資訊或無前兆的必中連鎖製造難度。

## 2. 現況盤點

### 已有資產

- `EnemyAI.gd` 提供通用追擊、普攻與全域尋路到攻擊格的 fallback。
- `BaseEnemyAI.gd`、`EnemyAIFactory.gd` 與 `BattleUnit._attach_enemy_ai()` 已提供「每個敵人掛一個 AI Node」的接點。
- `WarriorEnemyAI.gd`、`TrapThrowerEnemyAI.gd` 已展示特化腳本，但目前主要服務技能測試模式。
- `UnitData` / `unit_data.csv` 已有 `enemy_family`、`core_question_rel`、`level_band`、`ai_behavior_tag`。
- `HexGrid` / `IsoGrid` 已提供可達格、A*、高度、障礙、視線、地表、單位占格與位移所需資料。
- `SkillExecutor`、`SkillRuntimeBuilder`、`BasicAttackSystem`、`SurfaceSystem` 是既有戰鬥規則的執行中心。

### 目前缺口與風險

- 工廠只註冊 `warrior`、`trap_thrower`；其餘資料標籤皆回退通用 AI。
- 現有 `.tres` 敵人資源未普遍填入 `ai_behavior_tag`，資料來源尚未收斂。
- AI 自行執行普攻，未走 `BasicAttackSystem` 的共用規劃介面；技能也未走正式 `SkillExecutor` 候選／執行流程。
- 既有特化 AI 複製了回合動畫與行動迴圈；敵人增加後會造成大量重複與規則分岔。
- 部分判斷仍以 Manhattan distance 處理，與六角格距離不一致。
- 目前不存在隊伍層級意圖、格位保留、集火或連段協調。

## 3. 設計原則

1. **同規則執行**：AI 必須透過與玩家相同的 AP、CD、視線、地表、位移、狀態與傷害系統行動。
2. **資料優先、程式特例後置**：一般差異以 profile 與 modifier 表示；只有無法資料化的 Boss 機制才寫專屬策略模組。
3. **先合法、後評分**：候選行動必須先通過規則驗證，評分器只在合法候選中選擇。
4. **有限前瞻、可預測**：規劃只看 1–3 步行動；Boss 強招與隊伍連段應顯示意圖或保留反制窗口。
5. **可觀測**：開發版需能輸出候選、分數、落選原因、最後計畫與執行結果。

## 4. 正式架構

```text
BattleManager
  └─ EnemyAIController                 每個敵方單位的回合控制器
       ├─ EnemyAIContext               戰場快照、共通查詢與快取
       ├─ EnemyActionGenerator         產生合法候選
       ├─ EnemyActionScorer            依 profile / 難度評分
       ├─ EnemyActionPlanner           1–3 步有限規劃
       ├─ EnemyActionExecutor          重用共通戰鬥執行流程
       ├─ EnemyAIProfile               共用職能資料
       ├─ EnemyBehaviorModifier[]      個體特化資料／策略
       └─ BossPhaseController?         Boss 階段覆寫

Battle 級別
  └─ EnemyTeamBlackboard               集火、保護、格位與連段意圖
```

### 4.1 共用 profile

`EnemyAIProfile` 定義職能與可調權重，不承擔執行流程。第一批共用 profile：

| Profile | 對應現有標籤 | 主要偏好 |
|---|---|---|
| `pressure_melee` | warrior、raider、berserker | 貼身、收頭、推擠、壓迫低血目標 |
| `skirmish_ranged` | anti_mobility、controller_ranged | 維持射程、爭高地、遠離近戰 |
| `zone_controller` | disruptor、trap_thrower | 封路、鋪地表、推向危險格 |
| `support_summon` | summoner、resource_lock | 保護核心、補給、召喚與 AP 壓制 |
| `guardian` | defender、boss_guardian | 卡位、守護盟友、阻止突破 |
| `reaction_counter` | resonance_core | 利用／反制元素地表和狀態 |

### 4.2 單位特化 modifier

一個單位可在 profile 上疊加多個 `EnemyBehaviorModifier`。modifier 只能調整候選與分數，不能自行繞過行動驗證。

第一批 modifier：

- `PreferCliffExecution`：提高可造成墜落、裂谷或撞牆的位移行動分數。
- `RetreatFromMelee`：若仍可攻擊，優先尋找保留攻擊射程的後撤格。
- `ProtectAllyWithTag`：提高阻擋、守護與接近指定友軍的分數。
- `FocusHighMobility`：提高針對高移動／高速目標的分數。
- `ReserveAPForSkill`：避免把預定技能所需 AP 花在低價值移動或普攻。
- `PreferSurfaceCombo`：提高鋪設、引爆或推入地表連鎖的分數。

### 4.3 Boss 階段

Boss 使用 `BossAIProfile` 與多個 `BossPhaseProfile`。每個 phase 包含：

- 觸發條件：HP 閾值、回合數、隨從死亡、地表／狀態或黑板旗標。
- 進場效果：前兆、地形變化、召喚、技能冷卻重置等。
- 行為覆寫：技能優先順序、目標規則、禁用動作、對友軍的指令。
- 離場條件與下一階段。

專屬行為以 `BossBehaviorModule` 擴充；模組產出的行動仍須走相同的 validator / executor。Boss 大招須在 phase 或前一回合建立 `EnemyIntent`，讓玩家有明確反制資訊。

### 4.4 難度策略

`AIDifficultyPolicy` 與地圖生成用的 `RogueliteBattleDifficultyRule` 分離：前者只控制決策品質，後者繼續控制地圖、地表與地形密度。後續由 encounter 建立流程把兩者綁定。

| 策略層級 | 規劃 | 目標／技能 | 合作 |
|---|---|---|---|
| story | 單一步 | 最近／明顯可攻擊者；低頻使用技能 | 無 |
| normal | 1–2 步 | 評估擊殺、射程、危險地表 | 僅避免占用盟友格 |
| hard | 2 步 | 保留 AP、走位後施法、保護支援、避免不利地表 | 集火與格位保留 |
| challenge | 2–3 步 | 評估位移地形殺、地表連鎖、救援阻斷 | 集火、先後手連段、守護核心 |

難度只能擴大候選集、前瞻深度及評分資訊；不得讓 AI 無視 LoS、AP、CD 或尚未公開的玩家狀態。

### 4.5 敵方黑板

`EnemyTeamBlackboard` 是單場戰鬥、每回合刷新的共享資料：

- `focus_target_id`：隊伍本回合集火目標。
- `reserved_cells`：預定移動／施放位置，避免互相阻路。
- `planned_surface_cells`：預定鋪設或引爆的地表。
- `protected_unit_ids`：需被守護的 Boss／支援。
- `kill_windows`：預期可被擊殺的目標與負責者。

低難度只建立占格保護；hard 以上才會讀寫集火與格位；challenge 才安排地表與位移連段。

## 5. 行動管線

```text
建立 Context / 讀取黑板
  → 套用硬限制（死亡、AP、CD、挑釁、暈眩、定身）
  → 產生合法候選（普攻、技能、移動、撤退、守位、結束）
  → profile + modifier + difficulty 評分
  → 有限深度規劃
  → 發布意圖／保留格位
  → 執行前重新驗證
  → 執行一動並重新觀測
```

候選評分至少包含：預期傷害／擊殺、AP 效率、位移結果、地表與高度價值、生存風險、目標戰術價值、隊友配合、Boss 目標與可讀性懲罰。

## 6. 逐階段實作

### Phase A — 基礎模型與可觀測性

新增 `scripts/battle/ai/`：

- `EnemyAIProfile.gd`
- `EnemyBehaviorModifier.gd`
- `BossAIProfile.gd`
- `BossPhaseProfile.gd`
- `AIDifficultyPolicy.gd`
- `EnemyActionPlan.gd`
- `EnemyAIContext.gd`
- `EnemyTeamBlackboard.gd`

此階段不改變既有敵人的實際行為；目的是先固定資料契約與共通距離／隊伍查詢。

### Phase B — 共通行動 API

1. 從 `BattleManager` 玩家輸入流程抽出不依賴 UI 的 action validator / executor。
2. AI 普攻改用 `BasicAttackSystem` 的規劃與執行 API。
3. 技能候選與執行改走 `SkillExecutor`；補齊空地、AoE、兩段技能的 AI 目標表示。
4. 將 `EnemyAI.gd` 改為 legacy fallback，直到 profile 遷移完成。

### Phase C — 通用 Utility AI 與三個樣板

實作 generator、scorer、planner、executor；先遷移 warrior、scout、trap thrower。驗收三類行為：近戰壓迫、遠程風箏、可驗證的地形殺。

### Phase D — 資料收斂與特化

1. 在敵人 `.tres` 或單一 runtime 載入來源中明確指定 profile，避免 CSV／資源雙來源漂移。
2. 將目前 tag 全數映射至 profile；新增 modifier resource。
3. 移除各敵人重複的回合迴圈，只保留特殊 modifier 或策略模組。

### Phase E — Boss、難度與合作

1. 導入 Boss phase controller 和意圖顯示。
2. 在 encounter 建立時注入 `AIDifficultyPolicy`。
3. 建立 blackboard；依難度逐步開啟集火、格位、連段。
4. 加入決策 log、固定種子測試與戰鬥模擬指標。

## 7. 驗收與測試

- 新敵人只配置 profile 即可完成合法回合，不需要複製 AI 主迴圈。
- 特化單位可疊加 modifier，且不會越過 AP、CD、LoS、地表與狀態規則。
- Boss 至少能在 HP phase 切換時發布前兆並改變決策。
- 同一敵方編組在不同難度、相同數值下，能呈現可量測的決策品質差異。
- 固定測試場涵蓋：挑釁、無路、LoS 遮蔽、高低差、油／感電、可推裂谷、技能 CD、混編協作與 Boss phase。
- debug log 包含候選行動、合法性、分數、選擇原因與執行結果。

## 8. 實作切片

Phase A 至 Phase E 已完成第一輪實作。後續切片將集中在兩段式技能 action、戰鬥模擬測試、敵人專屬 modifier 資源與實際 Boss 模組內容。

## 9. 實作進度（2026-08-09）

- [x] Phase A：profile、modifier、difficulty、action、context、blackboard 資料契約。
- [x] Phase B：新增 `BattleActionService`；正式 AI 的移動、普攻與單階技能共用既有戰鬥執行器並在執行前重驗。
- [x] Phase C：完成 generator、scorer、planner、controller；所有敵人可進入 Utility AI，未知資料仍能依近／遠程推導 fallback profile。
- [x] Phase D：完成六種共用 profile 資源、tag 映射、單位 modifier hook 與 modifier catalog。
- [x] Phase E：完成難度策略映射、敵方 blackboard、Boss phase、Boss behavior module hook 與可開關的決策 log。

目前限制：兩段式技能仍由既有玩家流程管理，正式 AI 會略過這類技能，直到其 phase-1 / phase-2 選擇能以單一可重驗 action 表示。現有舊 `WarriorEnemyAI` / `TrapThrowerEnemyAI` 保留供版本比對，但工廠已改由正式 controller 接管。

### 企劃編輯 Resource（2026-08-23）

- [x] `EnemyAIUnitConfig` 成為單位 AI 的 Inspector 編輯入口；CSV 繼續只管理既有單位數值。
- [x] Unit Config Catalog 以敵人 ID alias 對應共享 Config，現有 13 種敵人已完成遷移。
- [x] behavior tag、Profile、Modifier 與 Difficulty 對照皆改為 `.tres` Catalog／Resource。
- [x] Modifier 數值不再寫死於 GDScript；Profile 預設 Modifier 改為直接 Resource 引用。
- [x] `support_summon`／Boss 的被保護角色身分改為 Profile 資料欄位。

企劃操作入口與新增敵人流程見 `resources/ai/README.md`。

### 驗證紀錄

- AI smoke test 曾完成腳本編譯、profile 載入、難度映射、modifier 與 blackboard 基本驗證。
- 後續 Godot headless 執行在 Windows 出現記憶體錯誤視窗，依目前決議暫停引擎執行測試；原因另案追查。
- 暫停後已完成靜態檢查：class name 唯一、所有 `res://` 引用存在、13 個敵人 tag 均有映射、敵人技能引用存在、CSV 可解析、`git diff --check` 通過。
- 已知既有場景問題：`BattleManager.get_jump_down_cells()` 在 IsoGrid 場景呼叫不存在的 `get_neighbors()`；不屬於本次 AI 新增程式，但會阻擋該場景的完整 runtime AI 測試。
