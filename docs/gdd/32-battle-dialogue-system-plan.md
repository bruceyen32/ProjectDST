# 戰鬥對話系統設計與實作計畫

> 狀態：三層框架已實裝，正式文本待製作  
> 更新日期：2026-09-09  
> 適用範圍：戰鬥節點的戰前、戰中、戰後角色短對話  
> 權威性：後續戰鬥對話功能、資料格式與驗收以本文件為準；世界觀與角色語氣仍以 [05-world-and-narrative.md](05-world-and-narrative.md) 為準。

## 0. 新對話交接摘要

本文件記錄的是完整規劃，不代表功能已存在。截至 2026-09-08，專案內尚無 `BattleDialogueDirector`、戰鬥對話 CSV 或角色氣泡 UI。

新工作階段可直接使用以下指令接續：

> 請依 `docs/gdd/32-battle-dialogue-system-plan.md` 實作戰鬥對話系統，從 P0 資料契約與測試樣本開始，接著完成 P1 基礎資料層與戰前對話；每階段完成後更新本文件的實裝現況，並執行 Godot headless project-load check。

第一個可玩的垂直切片應包含：一段戰前對話、一段不打斷操作的戰中角色氣泡、一段會延後結算按鈕出現的戰後對話，以及可在 Debug UI 強制觸發三者的功能。

---

## 1. 設計目的

戰鬥對話的目的不是建立 CRPG 式長篇分支對話，而是讓固定隊伍對當前敵人、戰況與玩家構築做出短而具體的反應。它應強化：

1. 角色個性與隊友關係。
2. 不同敵群、場地與 Boss 的遭遇辨識度。
3. 玩家本輪技能、被動、遺物與戰術選擇被世界「看見」的感覺。
4. 勝利、傷亡與失敗的情緒收束。
5. 重複爬塔時仍可能看到不同反應的期待感。

核心原則是「高頻短句、條件驅動、可重組」，並避免把操作節奏切碎。

### 1.1 需求範圍

系統須支援三種時機：

| 階段 | 時機 | 是否阻擋操作 | 主要呈現 |
|---|---|---:|---|
| 戰前 `pre_battle` | 進入戰鬥節點、單位與地圖完成建立後，正式開戰前 | 是 | 畫面下方緊湊對話框 |
| 戰中 `reactive` | 技能、傷害、低血量、擊殺、地形或 Boss 階段等條件成立時 | 否 | 說話角色旁的對話氣泡 |
| 戰後 `post_battle` | 勝負已決、戰鬥邏輯停止後，結算 UI 出現前 | 是 | 緊湊對話框；特殊內容可指定氣泡 |

任一階段沒有符合條件的對話時，流程必須立即繼續，不顯示空 UI，也不能造成可感知延遲。

### 1.2 第一版非目標

- 不做玩家選項或分支對話樹。
- 不讓對話本身改變戰鬥數值、掉落或關卡結果。
- 不做配音、嘴型同步、電影式運鏡或長篇 Cutscene。
- 不在資料中提供任意 GDScript／運算式執行能力。
- 不處理多人連線同步。
- 不把事件節點的特殊敘事強行納入本系統；日後可共用資料工具，但流程分開。

---

## 2. 玩家流程與 UX 規格

### 2.1 戰前對話

流程：

```text
讀入戰鬥場景
→ 建立地圖、我方與敵方單位
→ 鏡頭與 Battle UI 就緒，但戰鬥輸入尚未開放
→ 篩選並播放 0 或 1 組戰前對話
→ 對話結束／跳過
→ BattleManager.start_battle()
```

呈現規格：

- 使用畫面下方的緊湊對話框，顯示角色名、立繪／頭像與本文。
- 建議每組 2～5 句；單句應能在數秒內讀完。
- 提供「下一句」與「跳過」；可在設定中開啟自動播放。
- 對話期間地圖與已部署單位保持可見，但不可選取、移動或施放技能。
- 不使用 `get_tree().paused`，以明確戰鬥流程狀態封鎖輸入，避免 Tween 與 UI 一併停止。

#### 2.1.1 半身立繪席位與進退場

戰前與戰後對話框上方提供 `left`、`center`、`right` 三個半身立繪席位，但常態構圖以左右兩席為主：

- 兩人對話使用 `left` 與 `right`，中央保持空白，保留戰場視野與角色之間的視線空間。
- `center` 只在第三人實際加入當前對話時使用。中央角色略微後置或縮小，不能取代左右兩人的主要構圖地位。
- 目前說話者可位於任一席，以完整亮度、輕微前移或細微放大表示；其他在場角色降低亮度，但不因換人說話而互換位置。
- 對話進行中可讓角色進場、替換或退場。加入第三人時，既有左右角色位置不移動；角色離開後，其席位恢復空白。
- 替換角色時先讓原角色淡出，再由新角色從同一席淡入，避免兩張立繪交疊。減少動態效果開啟時改用短交叉淡化。
- 每一句台詞應能指定說話者與席位狀態；Presenter 維護的是三席的持續狀態，而不是每句只根據說話者重新排版。
- 半身立繪下緣藏入對話框後方，不使用獨立矩形角色卡。中央空席不得顯示框線、剪影或佔位圖示。

概念參考：`docs/design/concepts/battle_dialogue_two_sided_portrait_concept_v2.png`。第一版三人同時常駐的概念圖只保留為比較稿，不代表最終席位優先級。

### 2.2 戰中即時對話

流程：

```text
戰鬥系統產生語意事件 BattleDialogueFact
→ 條件篩選與仲裁
→ 進入短佇列
→ 在角色旁顯示氣泡
→ 到時自動消失，不改變玩家操作狀態
```

呈現規格：

- 氣泡錨定角色位置並隨單位移動，畫面邊緣須自動內縮。
- 使用 `CanvasLayer` 上的 `Control`，每幀以角色世界座標換算螢幕座標；不要直接重用 `BattleUnit.show_status_text()`。
- `mouse_filter = IGNORE`，不得擋住格子點擊、技能目標選擇或快捷鍵。
- 依字數顯示約 2.5～5 秒；設定頁可調整文字停留倍率。
- 同畫面最多 2 個氣泡；佇列最多 2～3 組。
- 氣泡互相避讓；角色死亡或節點失效時立即清除或改用後備說話者。
- 低優先內容若等待過久即捨棄，不可在事件已過後補播。
- 玩家可點擊氣泡提前關閉，但不是必要操作。

### 2.3 戰後對話

流程：

```text
BattleManager 判定勝負
→ 立即進入 BATTLE_END、停止 AI 與戰鬥輸入、保存隊伍 HP
→ 發出 battle_outcome_decided
→ 篩選並播放 0 或 1 組戰後對話
→ BattleManager.finalize_battle(winner)
→ 發出既有 battle_ended
→ BattleUI 顯示勝敗結果與繼續按鈕
```

呈現規格：

- 建議 1～4 句，負責收束剛才的具體結果，不應成為長結算演出。
- 預設使用戰前同一套緊湊對話框；個別資料可指定角色氣泡。
- 對話完成前不得顯示結果覆蓋層與繼續按鈕。
- 沒有符合內容、內容無有效說話者或玩家跳過時，立刻完成結算。
- 勝利與失敗均須走同一路徑；F2 強制勝利／失敗也不可繞過戰後對話。

### 2.4 可用性與無障礙

- 支援全域文字大小、播放速度／停留倍率、自動播放、減少動態效果與高對比氣泡。
- 戰前與戰後必須可完整跳過；戰中氣泡不要求玩家確認。
- 控制器與鍵盤焦點只能在阻擋式對話開啟時移入對話 UI，結束後歸還 Battle UI。
- 所有文本都透過多國語言 key 取得，不在場景或腳本硬寫顯示文字。

---

## 3. 系統架構

三種呈現共用同一套資料、條件與歷史，不能各自長出獨立規則：

```text
BattleDialogueDirector
├─ BattleDialogueDataLoader       讀入、正規化並索引 CSV
├─ BattleDialogueConditionEvaluator
│                                判斷靜態情境與即時事件條件
├─ BattleDialogueHistory          battle / act / run / profile 防重複
├─ PrePostDialoguePresenter       戰前、戰後阻擋式對話框
└─ BattleSpeechBubbleLayer        戰中非阻擋式角色氣泡與佇列
```

### 3.1 各元件責任

#### `BattleDialogueDirector`

- 持有本場 `BattleDialogueContext`、可重現 RNG 與事件序號。
- 接收戰前請求、戰鬥語意事件與勝負結果。
- 呼叫條件評估、候選仲裁、說話者解析與 Presenter。
- 保證一組對話只被記錄一次，並對 finalize 流程做冪等保護。
- 提供 Debug 查詢：候選、淘汰原因、佇列、歷史與最近事件。

#### `BattleDialogueDataLoader`

- 啟動時只載入一次資料；開發環境可手動 reload。
- 將規則以 `phase + trigger` 建立索引，禁止每幀掃描所有對話。
- 正規化大小寫、空白、清單與數值；保留原始列號供錯誤訊息使用。

#### `BattleDialogueConditionEvaluator`

- 只接受規則、情境快照、語意事件與歷史，不直接依賴 UI 節點。
- 回傳 `{eligible, failure_reasons}`，讓 Debug UI 能解釋為何沒出現。
- 常用條件採固定欄位；罕見邏輯才經 `custom_condition_id` 對應程式內白名單函式。

#### `BattleDialogueHistory`

- 管理已播放 ID、播放次數、說話者冷卻、每場上限與 HP 門檻穿越紀錄。
- 以穩定字串 ID 儲存；不保存 Node reference。
- 對 `battle`、`act`、`run`、`profile` 四種生命週期提供一致 API。

#### Presenter

- Presenter 只負責顯示、跳過與完成訊號，不自行決定哪段內容可播放。
- 顯示前以單位 ID 重新解析 Node，避免佇列中的角色已死亡／釋放。

---

## 4. 資料格式與企劃工作流程

採三份 CSV，把「出現規則」、「台詞順序」與「翻譯文字」分開。大量內容可在同一試算表的 Rules、Lines、Text 三個工作表編輯，再各自匯出 CSV。

### 4.1 規則表

路徑：`resources/dialogue/battle_dialogue_rules.csv`

建議欄位：

```csv
dialogue_id,enabled,phase,trigger,priority,weight,once_scope,cooldown_rounds,max_per_battle,node_types,encounter_ids,battle_profile_ids,theme_ids,min_act,max_act,min_floor,max_floor,difficulty_ids,winner,required_party,excluded_party,required_relics,required_passives,actor_id,actor_class,target_id,target_class,skill_ids,skill_tags,enemy_types,surface_ids,status_ids,hp_below,target_count_min,round_min,round_max,custom_condition_id
```

欄位語意：

| 欄位群 | 說明 |
|---|---|
| `dialogue_id` | 穩定且唯一的英文 snake_case ID；改台詞時不可任意換 ID |
| `enabled` | `true/false`，讓企劃暫停內容而不刪列 |
| `phase` | `pre_battle`、`reactive`、`post_battle` |
| `trigger` | 觸發事件；戰前通常為 `battle_loaded`，戰後為 `battle_outcome` |
| `priority` | 整數；先選最高優先層級，再於同層做權重抽選 |
| `weight` | 同優先層內的正數權重，不是每幀觸發機率 |
| `once_scope` | `none`、`battle`、`act`、`run`、`profile` |
| `cooldown_rounds` | 同一對話再次合格前至少相隔的輪數 |
| `max_per_battle` | 單場最多播放次數；空白採系統預設 |
| 節點欄位 | 節點種類、遭遇、戰鬥設定檔、主題、輪次、樓層與難度限制 |
| 隊伍欄位 | 必須／不得存在的角色、遺物與職業／隊伍被動 |
| actor/target 欄位 | 限制事件發起者與目標的 ID 或職業 |
| 技能與戰鬥欄位 | 技能 ID/tag、敵人類型、地表、狀態、血量、目標數、回合範圍 |
| `custom_condition_id` | 僅供固定白名單中的特殊條件；空白代表不用 |

通用填寫規則：

- 一格多值以 `|` 分隔，例如 `elite|boss`；空白代表不限制。
- ID 使用 runtime 的穩定 ID，不填本地化名稱。
- 範圍上下限空白代表無邊界。
- 含逗號、引號或換行的 CSV 儲存格必須使用標準 CSV 引號。
- 不依賴實體列順序決定優先級或台詞順序。

第一版標準 `trigger`：

- `battle_loaded`
- `round_started`
- `skill_used`
- `damage_resolved`
- `heal_resolved`
- `hp_threshold_crossed`
- `unit_defeated`
- `ally_defeated`
- `surface_created`
- `status_applied`
- `boss_phase_changed`
- `battle_outcome`

### 4.2 台詞表

路徑：`resources/dialogue/battle_dialogue_lines.csv`

```csv
dialogue_id,line_index,speaker,listener,text_key,presentation,duration_sec,delay_sec,emotion,portrait_slot,portrait_action,require_alive,interrupt_policy
```

| 欄位 | 說明 |
|---|---|
| `dialogue_id` | 對應規則表 ID |
| `line_index` | 從 0 開始的整數順序，同一 ID 不得重複 |
| `speaker` | 固定 unit ID 或動態 selector |
| `listener` | 可選，用於朝向、頭像或日後關係統計 |
| `text_key` | 對應翻譯表 key |
| `presentation` | 空白採階段預設；可指定 `panel` 或 `bubble` |
| `duration_sec` | 戰中氣泡停留秒數；空白時依字數計算 |
| `delay_sec` | 此句出現前的短延遲 |
| `emotion` | 頭像／氣泡樣式標籤，例如 `neutral`、`angry`、`hurt` |
| `portrait_slot` | 面板立繪位置：`left`、`center`、`right`、`none`；空白或 `auto` 會沿用角色原位置並只在左、右補位。第三人預設以明確資料替換左或右；`center` 僅供劇情指定的三人同框 |
| `portrait_action` | 立繪狀態：`show`／`replace` 顯示或替換、`hide` 單獨退場、`keep` 只更新焦點、`clear` 全部退場 |
| `require_alive` | 預設 `true`；旁白或特定戰後內容可為 `false` |
| `interrupt_policy` | `drop_if_busy`、`queue`、`replace_lower` |

支援的 `speaker`／`listener` selector：

- 固定角色 ID，例如 `player_mage`。
- `$actor`、`$target`：本次語意事件的發起者／主要目標。
- `$nearest_ally`：距 actor 最近的存活隊友。
- `$random_alive_ally`：符合條件的隨機存活隊友。
- `$narrator`：不綁定場上單位，使用旁白顯示。

若說話者不存在或死亡：

1. `require_alive=false` 時可繼續用面板呈現。
2. 有企劃指定 narrator 後備句時改用後備內容。
3. 否則跳過該組，不將無法顯示的內容算成已播放。

### 4.3 翻譯表

路徑：`resources/text/battle_dialogue_strings.csv`

```csv
key,zh_TW,en
battle_dialogue.pre.first_goblins.0,"又是哥布林。這次別讓油桶連成一片。","Goblins again. Keep those oil barrels apart this time."
battle_dialogue.reactive.fire_combo.0,"很好，現在整片都燒起來了。","Great. Now the whole place is on fire."
```

- `GameText` 應擴充為可載入多個 CSV source，沿用現有 locale fallback，不另做一套翻譯系統。
- key 建議格式為 `battle_dialogue.<phase>.<dialogue_id>.<line_index>`。
- speaker 名稱與 UI 標籤由角色／既有字串 key 解析，不在台詞列重複寫死。
- 匯出版本仍可由 Godot TranslationServer 優先提供翻譯；CSV 是目前開發期 fallback 與企劃來源。

### 4.4 完整資料範例

規則：

```csv
dialogue_id,enabled,phase,trigger,priority,weight,once_scope,cooldown_rounds,max_per_battle,node_types,encounter_ids,battle_profile_ids,theme_ids,min_act,max_act,min_floor,max_floor,difficulty_ids,winner,required_party,excluded_party,required_relics,required_passives,actor_id,actor_class,target_id,target_class,skill_ids,skill_tags,enemy_types,surface_ids,status_ids,hp_below,target_count_min,round_min,round_max,custom_condition_id
mage_fire_spread,true,reactive,surface_created,60,1,run,0,1,,,,,,,,,,,,player_mage,,,,mage,,,mage_fireball,fire|surface,,fire,,,3,,,
```

台詞：

```csv
dialogue_id,line_index,speaker,listener,text_key,presentation,duration_sec,delay_sec,emotion,require_alive,interrupt_policy
mage_fire_spread,0,$nearest_ally,$actor,battle_dialogue.reactive.mage_fire_spread.0,bubble,3.5,0,worried,true,queue
mage_fire_spread,1,$actor,$nearest_ally,battle_dialogue.reactive.mage_fire_spread.1,bubble,3.5,0.2,pleased,true,queue
```

範例代表「法師以火球術造成至少三格火焰地表，本輪只出現一次」，實際欄位值仍須由 loader 驗證；內容不應靠腳本硬編碼。

---

## 5. 條件情境與語意事件

### 5.1 戰鬥情境 `BattleDialogueContext`

進場時建立、必要時更新的靜態／低頻資料：

```gdscript
{
    "battle_seed": 0,
    "node_id": "",
    "node_type": "battle",
    "encounter_id": "",
    "battle_profile_id": "",
    "theme_id": "",
    "act_index": 1,
    "floor": 1,
    "difficulty_id": "",
    "party_unit_ids": [],
    "enemy_unit_ids": [],
    "party_skill_ids": [],
    "party_skill_tags": [],
    "class_passive_ids": [],
    "team_passive_ids": [],
    "relic_ids": []
}
```

戰後另建立結果快照：winner、經過回合、存活者、死者、各角色 HP 比例、最後攻擊／擊殺者、技能與 tag 使用次數，以及重要地表／狀態統計。規則只讀快照，不回頭掃描已釋放的戰鬥節點。

### 5.2 統一語意事件 `BattleDialogueFact`

對話系統不應散接每個傷害函式。戰鬥系統在穩定事件邊界發出統一 Dictionary：

```gdscript
{
    "event_id": "battle-42-action-7-surface-1",
    "action_id": "battle-42-action-7",
    "serial": 18,
    "type": "skill_used",
    "actor_unit_id": "player_mage",
    "actor_class_id": "mage",
    "target_unit_ids": ["enemy_goblin_01", "enemy_goblin_02"],
    "primary_target_unit_id": "enemy_goblin_01",
    "skill_id": "mage_fireball",
    "skill_tags": ["magic", "fire", "surface"],
    "target_count": 2,
    "amount": 38,
    "round": 2
}
```

事件保存 ID 與值快照，不保存到存檔的 Node reference。`event_id` 用於去重；同一招對多個目標產生多次傷害時，規則可依 `action_id` 限制只觸發一次。

### 5.3 事件產生位置

| 事件 | 建議來源 |
|---|---|
| `battle_loaded`、`round_started`、`unit_defeated`、`battle_outcome` | `BattleManager.gd` |
| `skill_used` | 現有技能完成流程／`EventBus.unit_used_skill` 的穩定出口 |
| `damage_resolved`、`heal_resolved`、`hp_threshold_crossed` | `CombatResolver.gd` 或統一數值結算出口 |
| `surface_created` | `SurfaceSystem.gd` |
| `status_applied` | `StatusSystem.gd` 與標準技能模組出口 |
| `boss_phase_changed` | `BossPhaseController.gd` |

`EventBus.gd` 新增：

```gdscript
signal battle_dialogue_fact_emitted(fact: Dictionary)
signal battle_outcome_decided(winner: String, snapshot: Dictionary)
```

對話 Director 可接收這兩個 signal；既有 `battle_ended` 保留為「戰後對話完成、可顯示結算並讓 RogueliteRun 計算結果」的最終事件。

---

## 6. 候選篩選與仲裁

每個事件只進行一次以下流程：

```text
依 phase + trigger 取得索引候選
→ 檢查節點、隊伍與構築等靜態條件
→ 檢查 actor、target、技能、傷害與回合等事件條件
→ 檢查 once_scope、冷卻、單場上限與有效說話者
→ 只保留最高 priority 層
→ 以 battle seed + event serial 做可重現的 weighted random
→ 預約說話者、加入佇列
→ 成功顯示第一句時寫入歷史
```

建議優先級：

| 類型 | priority 建議 |
|---|---:|
| 不可錯過的主線／Boss 關鍵反應 | 100 |
| Boss 階段、重要傷亡與特殊遭遇 | 80 |
| 構築、技能組合與戰術表現反應 | 60 |
| 一般角色風味與重複遭遇抱怨 | 30 |

節奏護欄：

- 一般戰鬥最多 2 組戰中對話；精英／Boss 可為 3～4 組。
- 兩組戰中對話至少相隔 4 秒。
- 同一說話者預設冷卻 1 個完整 round。
- 同畫面最多 2 個氣泡，待播佇列最多 3 組。
- 關鍵內容可 `replace_lower` 取代尚未顯示的低優先內容，但仍不能暫停玩家。
- 低優先佇列項目超過有效時間或其 event/action 已結束即捨棄。
- 絕不可在 `_process` 中反覆擲骰；只在新 fact 抵達時仲裁。

### 6.1 可重現隨機

同一場戰鬥、相同事件序列應得到相同抽選結果，方便測試與重播問題。RNG 種子由 `battle_seed`、事件 `serial` 與穩定的 phase/trigger hash 組合，不使用系統時間。內容權重調整可以改變未來版本結果，但同版本內必須穩定。

---

## 7. 歷史、存檔與防重複

### 7.1 生命週期

| Scope | 儲存內容 | 清除時機 |
|---|---|---|
| `battle` | 本場播放次數、說話者冷卻、事件去重、HP 門檻已穿越 | 戰鬥結束 |
| `act` | 本輪塔層已播放 ID／次數 | 進入下一 Act |
| `run` | 本次三 Act 挑戰已播放 ID／次數 | 新 Run |
| `profile` | 玩家檔案永久看過的 ID | 除非 Debug／重置存檔，不清除 |

### 7.2 接入現有存檔

- `_run_state` 新增 `dialogue_history`，至少包含 `act` 與 `run` 記錄；由既有 run checkpoint 一併序列化。
- `_persistent_state` 新增 `seen_dialogue_ids`，只保存 `once_scope=profile` 的內容。
- 提升 `RUN_CHECKPOINT_SCHEMA_VERSION`，並在 `_migrate_run_state()` 合併缺省欄位，舊存檔不得失效。
- 載入 checkpoint 不得清空 act/run 對話歷史，以免用讀檔反覆抽對話。
- 第一行實際成功顯示時即寫入 once history；如此中途強關重開也不能重抽候選。
- ID 被停用或刪除時，存檔中的舊 ID 可以保留並忽略，不做硬失敗。
- 當前版本不能在戰鬥中存檔，因此 battle-scope 暫存在記憶體；日後若加入中途戰鬥存檔，再將它納入戰鬥快照。

---

## 8. 現有程式接入點

以下是文件建立時的實際現況，不代表行號永久不變。

### 8.1 戰鬥開始

- `scripts/battle/BaseBattleLevelScene.gd` 現在於地圖與 UI 建立後直接呼叫 `battle_manager.start_battle()`。
- 改為建立／初始化 Director，並 `await director.play_pre_battle_if_any()` 後才開戰。
- 編輯器內重新開始 playtest 的第二個 `start_battle()` 路徑也要共用相同入口，避免 Debug 與正式流程分歧。

### 8.2 戰鬥結束

- `scripts/battle/BattleManager.gd` 的 `_on_unit_died()` 與 `force_end_battle()` 現在會直接發出 `EventBus.battle_ended`。
- 必須抽出單一、冪等的 `_decide_battle_outcome(winner)`：進入 `BATTLE_END`、清除選取、停止相機追蹤、保存 HP，然後發出 `battle_outcome_decided`。
- Director 完成／跳過戰後對話後呼叫唯一的 `finalize_battle(winner)`，該函式才發出一次 `battle_ended`。
- `BattleUI.gd` 仍只監聽 `battle_ended` 顯示結果，因此自然會等到對話完成。
- `RogueliteRun.gd` 仍只在 `battle_ended` 執行 `_resolve_battle_result()`，避免獎勵與節點進度提前或重複計算。
- `BattleUI.gd` 的 F2 強制勝／敗只能呼叫 `BattleManager.force_end_battle()`；移除或封死直接 emit 的 fallback，避免繞過戰後流程。

### 8.3 戰鬥情境 payload

`RogueliteRun._build_battle_payload()` 目前已有敵群、隊伍狀態、回程、Debug、備註、隨機地圖與難度資訊，但對話需要明確追加：

```gdscript
"battle_seed": ...,
"node_id": String(node.get("id", "")),
"node_type": String(node.get("type", "battle")),
"encounter_id": String(profile.get("encounter_id", "")),
"battle_profile_id": String(profile.get("profile_id", "")),
"theme_id": ...,
"act_index": int(_run_state.get("act_index", 1)),
"floor": int(node.get("floor", 0)),
"difficulty_id": String(profile.get("difficulty_id", "")),
"dialogue_history": ...
```

實際 key 名稱須與現有 node/profile schema 核對；若來源暫時不存在就給空值，不以顯示名稱替代 ID。

### 8.4 多國語言

- `scripts/localization/GameText.gd` 現在只讀 `resources/text/game_strings.csv`。
- 改為依序合併 `game_strings.csv` 與 `battle_dialogue_strings.csv`；重複 key 在 Debug build 應報錯，不靜默覆寫。
- 沿用既有 `TranslationServer` 優先、CSV fallback 的行為。

### 8.5 戰中氣泡

- `BattleUnit.show_status_text()` 是短暫狀態浮字，缺少背景、排隊、跟隨、避讓與可讀時間，不應擴張成對話系統。
- 建立獨立 `BattleSpeechBubbleLayer`；它持有 unit ID，顯示時再從 BattleManager 的單位集合解析實例。
- 所有氣泡 `mouse_filter=IGNORE`，並在場景離開、角色死亡與戰鬥結束時清空。

---

## 9. 企劃驗證與 Debug 工具

### 9.1 匯入驗證器

資料載入或獨立驗證腳本須檢查：

- 空白或重複 `dialogue_id`。
- 規則沒有台詞，或台詞指向不存在規則。
- `line_index` 重複、非整數或中間缺號。
- 缺少翻譯 key、`zh_TW`／`en` 必填語言為空。
- 無效的 phase、trigger、once_scope、presentation、interrupt_policy。
- 不存在的角色、職業、技能、技能 tag、遺物、被動、敵人、狀態或地表 ID。
- 上下限顛倒、負權重、負冷卻或不合理 HP 比例。
- 互相矛盾或在指定 phase 永遠不會成立的條件。
- 無法解析的 speaker selector。
- 條件完全相同、可能互相搶占的重複規則。
- CSV 引號、逗號與換行解析錯誤。

錯誤報告需包含檔案、實體列、欄名、ID 與修正提示；會讓規則失效的問題列為 Error，可疑但可運行者列為 Warning。單列錯誤不得讓整份有效資料全部無法測試。

### 9.2 F2 Debug UI

新增「Dialogue」頁籤：

- 顯示當前 phase、戰鬥 context、最近 facts、目前氣泡與待播佇列。
- 列出所有候選；每條顯示 eligible 或逐項 failure reason。
- 依 `dialogue_id` 強制播放。
- 模擬標準 trigger/fact，並可填 actor、target、skill、amount、round。
- 切換／略過戰前與戰後階段。
- 清除 battle／act／run history；清除 profile history 須二次確認並明示會改存檔。
- 顯示目前語系的完整台詞與缺字串警告。
- F2 強制勝利、失敗必須走正式 outcome → post → finalize 流程。

Debug log 建議格式：

```text
[Dialogue] fact=skill_used serial=18 candidates=4 eligible=2 selected=mage_fire_spread
[Dialogue] rejected=rogue_finisher reason=actor_class requires rogue; skill_tags requires finisher
```

---

## 10. 測試與驗收

### 10.1 自動測試

1. 三份 CSV 可讀取、清單與空欄位正確正規化。
2. locale 完整匹配、語言 fallback、缺 key fallback 正確。
3. 靜態 context 與 fact 條件各自能通過／淘汰候選並回報原因。
4. 最高優先層與加權抽選正確；相同 seed 和事件序列可重現。
5. `once_scope`、冷卻、單場上限、global gap 與 action 去重正確。
6. act/run/profile 歷史經存檔讀取後仍生效，舊 schema 可遷移。
7. 固定與動態 speaker 可解析；死亡或不存在時能跳過／fallback。
8. 沒有候選時戰前與戰後流程立即完成。
9. 戰前對話未結束前 `BattleManager.start_battle()` 不會執行。
10. 戰後對話未結束前不 emit `battle_ended`，完成後只 emit 一次。
11. Debug 強制勝敗與正常勝敗走相同流程。
12. 戰中氣泡不改變 BattleState、不取得輸入焦點、不暫停 AI 或動畫。
13. 無效資料能精確回報列與欄，不拖垮其他有效內容。

### 10.2 手動驗收

- 進入有／無戰前台詞的節點，確認開始時機、下一句、自動播放與跳過。
- 在移動、選技能與選目標時觸發氣泡，確認玩家仍能完整操作。
- 同時觸發多個事件，確認上限、避讓、優先級、取代與過期捨棄。
- 氣泡顯示期間移動、死亡、移出鏡頭與切換鏡頭，確認追蹤和清除。
- 分別正常勝利、正常失敗、F2 強制勝敗，確認先對話後顯示繼續按鈕。
- 存檔讀檔後確認 act/run/profile once 對話不會重新抽取。
- 連續打至少 10 場，確認一般戰鬥不因反應台詞過密而疲勞。
- 測試至少兩種文字大小與 `zh_TW`、`en`，確認氣泡不截字、面板不溢出。

### 10.3 完成定義

- 三階段皆可由資料選出 0 或 1 組對話並正確呈現。
- 戰中對話完全不打斷操作；戰前／戰後只阻擋各自應阻擋的流程。
- 戰後對話確實控制結果 UI 與 Roguelite 結算時機。
- 對話內容不需修改 GDScript 即可新增、停用、翻譯與調權重。
- 讀檔不會洗掉已播放歷史，也不會重複結算。
- F2 可解釋「為何這段沒有出現」，而不只提供強制播放。
- 驗證器、自動測試、Godot headless project-load check 全部通過。

---

## 11. 分階段實作計畫

### P0：資料契約與測試樣本

- 建立 Rules、Lines、Text 三份 CSV header 與資料類別／Dictionary contract。
- 建立最小驗證器與 loader 測試。
- 凍結 phase、trigger、speaker selector 與 once_scope 名稱。
- 先放 3 組測試對話，不急著大量寫正式內容。

完成條件：錯誤資料可定位，有效資料可形成按 `phase + trigger` 索引的 catalog。

### P1：共用核心與戰前對話

- 實作 DataLoader、ConditionEvaluator、History、Director 骨架。
- 擴充 battle payload 的敘事情境。
- 建立 PrePostDialoguePresenter。
- 將正式進場與 editor playtest 都改為先詢問戰前對話再 `start_battle()`。
- F2 可檢視候選與依 ID 強制播放戰前內容。

完成條件：有匹配時先播、無匹配時立即開戰，且開戰只會發生一次。

### P2：勝負拆分與戰後對話

- 新增 `battle_outcome_decided` 與冪等 `finalize_battle()`。
- 正常勝敗、F2 強制勝敗全部改走統一入口。
- Director 完成戰後內容後才 finalization。
- 確認 `BattleUI` 和 `RogueliteRun` 只由最終 `battle_ended` 驅動。

完成條件：戰後短對話播放完畢前，結果覆蓋層、繼續按鈕與節點獎勵皆不會提早出現。

### P3：戰中語意事件與角色氣泡

- 建立統一 fact schema、event/action ID 與標準事件出口。
- 先接 `skill_used`、`damage_resolved`、`hp_threshold_crossed`、`unit_defeated`、`round_started`。
- 實作氣泡跟隨、邊界夾取、避讓、佇列、優先取代與過期丟棄。
- 再接地表、狀態與 Boss phase。

完成條件：可在不中斷任何戰鬥輸入的情況下，穩定觸發至少五類條件反應。

### P4：跨戰鬥歷史與可重現抽選

- 將 act/run history 寫入 `_run_state`，profile history 寫入 `_persistent_state`。
- 提升 checkpoint schema 並完成 migration。
- 導入 battle seed + event serial 的可重現權重抽選。
- 驗證讀檔、重進節點與失敗回城不會錯誤重播。

完成條件：四種 once scope 與存讀檔行為全部通過自動測試。

### P5：企劃工具、多國語言與完整驗證

- 擴充 `GameText` 為多 CSV source。
- 完成 ID 交叉驗證與 Error／Warning 報告。
- 完成 F2 Dialogue 頁籤、fact 模擬、失敗原因與歷史管理。
- 加入文字大小、停留倍率、自動播放、減少動態與高對比設定。

完成條件：企劃可只改 CSV，透過 F2 找出內容未出現的明確原因並在兩種語言驗證。

### P6：內容垂直切片與節奏調整

第一批至少製作 12 組：

- 戰前 3 組：一般遭遇、精英、Boss 各一。
- 戰中 6 組：技能／元素組合、低血量、重大傷害、隊友倒下、場地反應、Boss 階段各一。
- 戰後 3 組：順利勝利、慘勝／有傷亡、失敗各一。

總台詞量建議 25～35 句，覆蓋當前核心四名角色。用至少一場一般、一場精英、一場 Boss 進行人工節奏測試，再決定正式內容產量。

完成條件：三類戰鬥各自有辨識度，連打 10 場不過密，也不會因嚴格條件而完全沉默。

---

## 12. 主要風險與防護

| 風險 | 防護方式 |
|---|---|
| 勝負 signal 拆分造成重複獎勵或卡死 | 只有冪等 `finalize_battle()` 能 emit `battle_ended`；所有正常與 Debug 路徑共用 |
| 一招對多目標產生大量 fact，對話連發 | `action_id` 去重、global gap、單場上限與過期丟棄 |
| 佇列保存的角色在播放前死亡 | 只存 unit ID，顯示前重新解析並檢查 `require_alive` |
| 用全域 pause 導致 UI／Tween 也停止 | 用 Battle flow/input gate，不使用 SceneTree pause |
| 氣泡擋操作或跑出畫面 | CanvasLayer、`mouse_filter=IGNORE`、螢幕座標追蹤與 viewport clamp |
| 條件 DSL 失控、企劃資料難除錯 | 常用固定欄位 + 少量白名單 `custom_condition_id`，Debug 顯示 failure reason |
| 對話隨機無法重現問題 | 固定 battle seed + event serial；不使用時間種子 |
| 內容量增加後翻譯表與規則失聯 | 三表交叉驗證、穩定 ID、匯入錯誤含列／欄資訊 |
| 讀檔可洗對話或重播關鍵內容 | 第一行成功顯示即記錄，act/run/profile history 納入相應存檔 |
| 敘事搶走戰棋節奏 | 短句、戰中不阻擋、每場上限、跳過與可調停留時間 |

---

## 13. 實裝現況追蹤

| 階段 | 狀態 | 備註 |
|---|---|---|
| P0 資料契約與樣本 | 已完成 | 已建立 Rules、Lines、Text 三份 CSV 與最小 catalog loader／驗證錯誤收集。 |
| P1 共用核心與戰前 | 已完成 | `BattleDialogueDirector` 在戰鬥啟動前篩選並播放可跳過的面板對話。 |
| P2 戰後與結算 gating | 已完成 | 勝負先發出 `battle_outcome_decided`，待 Director 完成戰後面板後才 emit `battle_ended`。 |
| P3 戰中 fact 與氣泡 | 已完成 | 已接入回合、技能、低血量與死亡 facts；CanvasLayer 氣泡不攔截輸入，具 2 顯示／3 佇列上限與逾時清除。 |
| P4 歷史與存檔 | 已完成 | 已將 act/run/profile seen ID 寫入 run checkpoint 與 persistent state；Act 轉換時清空 act scope。 |
| P5 工具與多國語言 | 已完成 | `GameText` 合併來源，資料 loader 檢查 ID／台詞連號，Battle UI 可用 F4 檢視候選與淘汰原因。 |
| P6 內容垂直切片 | 框架樣本完成 | 已有 12 組資料驅動暫代對話、25 句 zh_TW/en 測試文本；正式角色內容仍待後續撰寫。 |

### 13.1 三層觸發架構（P7–P11）

所有內容仍由同一個 Director、ConditionEvaluator、History 與 Presenter 處理；`source_layer` 只代表敘事來源，不會建立彼此不相容的播放系統。

| 來源層 | `source_layer` | 建議 priority | 資料來源與用途 |
|---|---|---:|---|
| 關卡通用 | `encounter` | 20–60 | 敵人組成、環境主題、關卡類型、Act／樓層、隊伍與構築、即時戰況 |
| 角色關係 | `relationship` | 55–79 | 角色配對的 affinity／respect／tension／debt，以及最近兩場的語意事件 |
| 任務劇情 | `quest` | 80–100 | 任務 state、stage、required flags 與 excluded flags |

共同規則欄位新增：

```text
source_layer,exclusivity_group,
relationship_pair,min_affinity,max_affinity,min_respect,max_respect,
min_tension,max_tension,min_debt,max_debt,relationship_event_ids,
required_quest_ids,required_quest_states,required_quest_stages,
required_quest_flags,excluded_quest_flags
```

- `relationship_pair` 使用兩個穩定 unit ID，例如 `player_cleric|player_mage`；程式會以字典序轉成 canonical key。
- `exclusivity_group` 相同時只保留該群最高 priority，之後再與其他群共同仲裁。因此主線可自然擋下同時發生的閒聊，但未衝突的時機仍可交錯出現。
- 關係值只存在本次 Run，範圍固定為 -100～100；checkpoint schema 4 會保存關係值、近期事件與任務快照。
- 關係事件統一經 `EventBus.emit_relationship_event(event)` 送入。標準事件為 `rescued_ally`、`guarded_ally`、`combo_assist`、`friendly_fire_surface`、`abandoned_ally`、`quest_alignment`、`quest_conflict`、`boss_victory_together`。
- 任務資料可用 `set_quest_state()`、`set_quest_stage()`、`set_quest_flag()` 更新；Director 在每次仲裁前取得新快照。
- 關係層同一配對每場最多播放一次；戰中仍受全域四秒間隔與單場上限保護。任務層自己的最短間隔為八秒。
- `relationship_combo_placeholder` 與 `quest_battle_placeholder` 是管線驗證資料，不是正式劇情；兩者及所有框架 UI 字樣都以 `GameText` key 取得 zh_TW/en。

| 階段 | 狀態 | 備註 |
|---|---|---|
| P7 狀態與資料契約 | 已完成 | Rules CSV、關係 pair state、quest flags、schema 4 migration。 |
| P8 關係事件管線 | 已完成 | 標準 delta、去重、近期事件窗口、EventBus 入口與 Boss 共鬥事件。 |
| P9 三層仲裁 | 已完成 | source priority、互斥群組、權重抽選、層級節奏與配對單場限制。 |
| P10 任務與暫代文本 | 已完成 | 任務 state/stage/flags 條件、checkpoint 快照及 zh_TW/en 樣本。 |
| P11 可觀測性與測試 | 已完成 | F4 顯示 layer／priority／group，並有三層 loader/evaluator 自動測試。 |

### 本次實作檔案與限制

- 新增：`resources/dialogue/battle_dialogue_rules.csv`、`resources/dialogue/battle_dialogue_lines.csv`、`resources/text/battle_dialogue_strings.csv` 與 `scripts/dialogue/` 的核心、Presenter、Director。
- 修改：`EventBus.gd`、`GameText.gd`、戰鬥開始／結束流程與 roguelite battle payload。
- 實作包含 P0–P6 的首輪功能；目前 F4 為候選診斷入口（F2 保留給既有技能注入工具）。資料契約仍保留欄位以支援後續擴充特殊條件與更完整的企劃驗證。

每完成一個階段，必須同步更新此表、實際新增／修改的檔案清單、已知限制與測試結果，讓新對話能只讀本文件就判斷下一步。
