# 第一章劇情實裝與預覽

- 文本：`resources/text/story_dialogue_strings.csv`，沿用台灣口語與已核定的第一章台詞。
- 場次與固定地圖：`scripts/dialogue/ChapterOneStory.gd`。CSV 的同場次列順序即播放順序，章節標題不當成台詞。
- 第一戰演出：`scripts/dialogue/FirstBattleStoryDirector.gd`。只做固定 2D 俯視鏡頭平移，沒有旋轉或縮放。
- 前庭：首次進入播放 opening；隊伍完成出發準備後，首次出發播放 first_departure。
- 第一戰：我方固定在畫面下方、敵人在上方；先顯示我方四人，第六句莉菈說「有東西過來了」時生成三隻野豬；第十句回看我方；結束後交還操作。
- 對話不提前開始回合、不消耗 AP、不造成傷害。跳過會完成敵人生成、終止鏡頭平移並還原操作。
- 播放紀錄使用 profile 範圍。首次通關前保留固定戰場，重試不重播已看過的台詞；首次通關後回到一般隨機遭遇。
- 旁白以合成斜體顯示，說話者欄位隱藏；戰鬥開場沒有旁白。戰鬥與出發區沿用同一套大型半身立繪位置與大小，四人左右版本依頭部標記校正比例與取景。

## 隔離測試／重新看劇情

下列測試會使用記憶體中的新玩家狀態，不清除或改寫實際存檔。完整流程包含：前庭開場、出發對話、固定配置跨種子一致、敵人生成時機、完整播放、提前跳過、重試與通關後一般配置。

```powershell
& 'D:\GodotEngine\Godot_v4.6.1-stable_win64_console.exe' --headless --path . --log-file .godot/chapter-one-test.log --script scripts/roguelite/tests/ChapterOneStorySmokeTest.gd
```

取得遊戲畫面預覽（使用實際渲染視窗，自動播放並結束）：

```powershell
& 'D:\GodotEngine\Godot_v4.6.1-stable_win64_console.exe' --path . --rendering-method gl_compatibility --log-file .godot/chapter-one-capture.log --script scripts/roguelite/tests/ChapterOneStorySmokeTest.gd -- --capture
```

預覽輸出於本資料夾：`chapter01-opening-preview.png`、`chapter01-first-battle-before-enemies.png`、`chapter01-first-battle-enemy-reveal.png`、`chapter01-first-battle-playable.png`。
