# 劇情／任務進度與除錯選單

開發版遊戲頂部有「進度除錯 F8」按鈕；任一場景也可按 F8 開啟／關閉。Esc 關閉。正式 release build 不提供此選單。

## 操作

1. 選擇第一章快捷設定，或自行編輯旗標、任務狀態、階段與任務旗標。
2. 按「套用到存檔」。只修改進度，不更動隊伍、技能、遺物、路線或發放任務獎勵。
3. 如需重看，回到前庭或重新進入相應事件。已在播放的對話及已建立的戰場不會立即重建。

快捷設定（只是草稿，必須再按套用）：

| 快捷設定 | 開場 | 首次出發 | 第一戰對話 | 第一戰通關 |
| --- | --- | --- | --- | --- |
| 從開場重看 | 未看 | 未看 | 未看 | 未通關 |
| 出發前 | 已看 | 未看 | 未看 | 未通關 |
| 第一戰前 | 已看 | 已看 | 未看 | 未通關 |
| 第一戰已通過 | 已看 | 已看 | 已看 | 已通關 |

「重新讀取／丟棄草稿」回到目前存檔值，關閉未套用的選單也會丟棄草稿。「還原上次套用」還原本次遊戲執行期間最後一次成功套用的進度，不跨程式重啟保留。快捷設定只改第一章四項，不清除其他旗標或任務。

選單開啟時暫停遊戲；關閉時恢復原先暫停狀態，不能意外解除既有暫停。

## 狀態與持久化

- `RogueliteRun` 是進度入口。`progress_flags` 支援布林、數字、文字；`story.` 前綴限定布林，作為劇情是否已完成的旗標。
- 第一章沿用既有 key：`story.ch01.opening`、`story.ch01.first_departure`、`story.ch01.first_battle`、`story.ch01.first_battle_cleared`。
- 舊存檔的 `seen_dialogue_ids` 會自動映射到劇情旗標；更改旗標會同步舊播放紀錄，避免兩份狀態矛盾。非主線對話紀錄不受影響。
- 任務沿用 `EventBus` 的 `state`、`stage`、`flags`。狀態預設提供 `available`、`active`、`completed`、`failed`；既有其他狀態也能保留。階段為穩定文字 ID，flags 為文字 ID 陣列。
- 主線旗標與任務快照存於既有 `user://roguelite_persistent_state.json`。任務正常變更也會保存；開始新 Run 不清除主線／任務進度。
- 除錯套用時同步既有續玩 checkpoint 的任務快照，只改 `quest_states`，保留其中所有 run 資料。若同步失敗會在畫面提示。
- 無效資料不寫入；寫入失敗會恢復記憶體內的原進度並顯示錯誤。

## 程式入口

```gdscript
RogueliteRun.set_progress_flag("story.ch01.opening", true)
if RogueliteRun.has_progress_flag("story.ch01.opening"):
    pass
var clue_count = RogueliteRun.get_progress_flag("quest.caravan.clue_count", 0)
RogueliteRun.set_progress_flag("quest.caravan.clue_count", clue_count + 1)

EventBus.ensure_quest_exists("caravan_search")
EventBus.set_quest_state("caravan_search", "active")
EventBus.set_quest_stage("caravan_search", "tower_clue")
EventBus.set_quest_flag("caravan_search", "heard_bell", true)
```

`get_progress_snapshot()` 取得獨立快照；`apply_progress_snapshot(flags, quests)` 驗證、套用及保存整份進度，回傳 `{ok, message}`；`undo_progress_edit()` 還原上次成功修改。

任務 ID 和階段目前由劇情程式／資料決定。此機制不自動建立任務目標、發獎勵或完成尚未實裝的劇情，只提供判斷與除錯所需的進度狀態。

## 驗證

`scripts/roguelite/tests/ProgressFlagsSmokeTest.gd` 使用 `.godot/` 下的隔離測試檔案，不修改玩家存檔；測試舊紀錄相容、磁碟保存／讀回、checkpoint 同步、無效資料、寫入失敗回復、快捷設定、任務編輯、草稿取消、還原與暫停。

```powershell
& 'D:\GodotEngine\Godot_v4.6.1-stable_win64_console.exe' --headless --path . --log-file .godot/progress-test.log --script scripts/roguelite/tests/ProgressFlagsSmokeTest.gd
```
